package org.porttesting.drive;

import android.app.Activity;
import android.content.Intent;
import android.content.IntentSender;
import android.os.Handler;
import android.os.Looper;

import com.google.android.gms.auth.api.identity.AuthorizationRequest;
import com.google.android.gms.auth.api.identity.AuthorizationResult;
import com.google.android.gms.auth.api.identity.ClearTokenRequest;
import com.google.android.gms.auth.api.identity.Identity;
import com.google.android.gms.common.api.ApiException;
import com.google.android.gms.common.api.Scope;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Collections;
import java.util.List;
import java.util.Set;

/** Returns Android's Google consent result and access token to CloudSync. */
public final class DriveAuthorization extends GodotPlugin {
    private static final int REQUEST_CODE_BASE = 8192;
    private static final String DRIVE_FILE = "https://www.googleapis.com/auth/drive.file";
    private static final List<Scope> SCOPES = Collections.singletonList(new Scope(DRIVE_FILE));
    private final Handler ui = new Handler(Looper.getMainLooper());
    private int activeRequest;
    private int consentRequestCode;
    private Runnable timeout;

    public DriveAuthorization(Godot godot) {
        super(godot);
    }

    @Override
    public String getPluginName() {
        return "DriveAuthorization";
    }

    @Override
    public Set<SignalInfo> getPluginSignals() {
        return Collections.singleton(new SignalInfo("authorization_result", Integer.class, String.class, String.class));
    }

    @UsedByGodot
    public void authorize(int request, boolean interactive, String rejectedToken) {
        Activity activity = getActivity();
        if (activity == null) {
            ui.post(() -> finish(request, "", "unavailable"));
            return;
        }
        activity.runOnUiThread(() -> {
            if (activeRequest != 0) {
                finish(request, "", "busy");
                return;
            }
            activeRequest = request;
            timeout = () -> cancelRequest(activity, request, "timeout");
            ui.postDelayed(timeout, interactive ? 120_000 : 30_000);
            var client = Identity.getAuthorizationClient(activity);
            var builder = AuthorizationRequest.builder().setRequestedScopes(SCOPES);
            if (interactive) {
                builder.setPrompt(AuthorizationRequest.Prompt.SELECT_ACCOUNT);
            }
            Runnable start = () -> client.authorize(builder.build())
                .addOnSuccessListener(result -> {
                    if (activeRequest != request) {
                        return;
                    }
                    if (!result.hasResolution()) {
                        accept(request, result);
                    } else if (!interactive) {
                        finish(request, "", "consent_required");
                    } else {
                        try {
                            consentRequestCode = REQUEST_CODE_BASE + (request & 4095);
                            activity.startIntentSenderForResult(result.getPendingIntent().getIntentSender(),
                                consentRequestCode, null, 0, 0, 0);
                        } catch (IntentSender.SendIntentException e) {
                            finish(request, "", "unavailable");
                        }
                    }
                })
                .addOnFailureListener(error -> fail(request, error));
            if (rejectedToken.isEmpty()) {
                start.run();
            } else {
                client.clearToken(ClearTokenRequest.builder().setToken(rejectedToken).build())
                    .addOnSuccessListener(ignored -> {
                        if (activeRequest == request) {
                            start.run();
                        }
                    })
                    .addOnFailureListener(error -> fail(request, error));
            }
        });
    }

    @UsedByGodot
    public void cancelAuthorization(int request) {
        Activity activity = getActivity();
        if (activity != null) {
            ui.post(() -> cancelRequest(activity, request, "cancelled"));
        }
    }

    @UsedByGodot
    public void clearToken(String token) {
        Activity activity = getActivity();
        if (activity == null || token == null || token.isEmpty()) {
            return;
        }
        activity.runOnUiThread(() -> Identity.getAuthorizationClient(activity)
            .clearToken(ClearTokenRequest.builder().setToken(token).build()));
    }

    private void cancelRequest(Activity activity, int request, String error) {
        if (activeRequest != request) {
            return;
        }
        int activityRequestCode = consentRequestCode;
        finish(request, "", error);
        if (activityRequestCode != 0) {
            activity.finishActivity(activityRequestCode);
        }
    }

    @Override
    public void onMainActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode != consentRequestCode || activeRequest == 0) {
            return;
        }
        int request = activeRequest;
        Activity activity = getActivity();
        if (resultCode == Activity.RESULT_CANCELED) {
            finish(request, "", "cancelled");
            return;
        }
        if (activity == null || data == null || resultCode != Activity.RESULT_OK) {
            finish(request, "", "unavailable");
            return;
        }
        try {
            accept(request, Identity.getAuthorizationClient(activity).getAuthorizationResultFromIntent(data));
        } catch (ApiException e) {
            fail(request, e);
        }
    }

    private void accept(int request, AuthorizationResult result) {
        String token = result.getAccessToken();
        if (token == null || token.isEmpty() || !result.getGrantedScopes().contains(DRIVE_FILE)) {
            finish(request, "", "consent_required");
            return;
        }
        finish(request, token, "");
    }

    private void fail(int request, Exception error) {
        if (activeRequest == request) {
            finish(request, "", error instanceof ApiException exception
                ? "status_" + exception.getStatusCode() : "unavailable");
        }
    }

    private void finish(int request, String token, String error) {
        if (activeRequest == request) {
            ui.removeCallbacks(timeout);
            activeRequest = 0;
            consentRequestCode = 0;
        }
        emitSignal("authorization_result", request, token, error);
    }
}
