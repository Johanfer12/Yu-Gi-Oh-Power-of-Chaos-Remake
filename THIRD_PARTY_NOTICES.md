# Third-party notices

## Audio conversion

The Windows converter uses SoundFile 0.13.1 (BSD-3-Clause), CFFI (MIT) and
libsndfile 1.2.2 (LGPL-2.1-or-later), including Vorbis/OGG codec components.
The packaged launcher's Licenses folder includes their notices, the matching
libsndfile 1.2.2 source archive and the Xiph codec copyright notices.

Sources: https://github.com/bastibe/python-soundfile/tree/0.13.1,
https://github.com/libsndfile/libsndfile/tree/1.2.2,
https://github.com/xiph/vorbis/tree/v1.3.7,
https://github.com/xiph/ogg/tree/v1.3.5.

## Android tools downloaded by the launcher

The optional APK builder prepares tools in `PoC Data/android/tools/`, separate
from game resources. Downloads are from the official upstream releases and
verified against pinned SHA-256 hashes. Tool archives are removed after extraction;
their bundled notices and license files remain with the installed tools.

- Godot 4.7.2 and matching export templates: MIT and upstream third-party notices.
  https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable
- Eclipse Temurin OpenJDK 21: GPLv2 with Classpath Exception and bundled notices.
  https://adoptium.net/about/ and https://openjdk.org/legal/gplv2+ce.html
- Google Android SDK Build Tools 35.0.1 and Platform Tools 37.0.1: Android SDK
  license and included notices. The launcher links the terms and requires acceptance
  before initial setup: https://developer.android.com/studio/terms

No developer signing key is distributed. A persistent debug key is generated
locally in `PoC Data/android/signing/` for the user's own builds.

## Feather icons

The SVG icons embedded in game/scenes/launcher/launcher_controls.gd are based on
Feather (volume-2, volume-x, settings, x, check).
Upstream: https://github.com/feathericons/feather
License source: https://github.com/feathericons/feather/blob/main/LICENSE

The following license applies only to those icons, not to the rest of this project.

The MIT License (MIT)

Copyright (c) 2013-2023 Cole Bemis

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Cinzel Decorative font

`game/assets/fonts/CinzelDecorative-Bold.ttf` is Cinzel Decorative by Natanael Gama (Ndiscovered),
licensed under the SIL Open Font License 1.1 (OFL-1.1).
Upstream: https://github.com/NDISCOVER/Cinzel

## Game-icons.net Egyptian icons

The 7 SVG icons under `game/assets/icons/egypt/` used in the launcher background pattern are from
[game-icons.net](https://game-icons.net/) and licensed under Creative Commons Attribution 3.0 Unported (CC BY 3.0):

- `ankh.svg`, `gold-scarab.svg` by Lorc (https://lorcblog.blogspot.com/)
- `anubis.svg`, `djed-pillar.svg`, `eye-of-horus.svg`, `great-pyramid.svg`, `horus.svg` by Delapouite (https://delapouite.com/)

License: https://creativecommons.org/licenses/by/3.0/
Modifications: background square removed and foreground set to solid white for runtime tinting.


## Liberation fonts

Liberation Sans Regular, Liberation Sans Bold and Liberation Mono Bold from
Liberation Fonts 2.1.5 are distributed unmodified for the Joey card-detail panel.
Upstream: https://github.com/liberationfonts/liberation-fonts/releases/tag/2.1.5.

Digitized data copyright (c) 2010 Google Corporation
	with Reserved Font Arimo, Tinos and Cousine.
Copyright (c) 2012 Red Hat, Inc.
	with Reserved Font Name Liberation.

This Font Software is licensed under the SIL Open Font License,
Version 1.1.

This license is copied below, and is also available with a FAQ at:
http://scripts.sil.org/OFL

SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007

PREAMBLE The goals of the Open Font License (OFL) are to stimulate
worldwide development of collaborative font projects, to support the font
creation efforts of academic and linguistic communities, and to provide
a free and open framework in which fonts may be shared and improved in
partnership with others.

The OFL allows the licensed fonts to be used, studied, modified and
redistributed freely as long as they are not sold by themselves.
The fonts, including any derivative works, can be bundled, embedded,
redistributed and/or sold with any software provided that any reserved
names are not used by derivative works.  The fonts and derivatives,
however, cannot be released under any other type of license.  The
requirement for fonts to remain under this license does not apply to
any document created using the fonts or their derivatives.



DEFINITIONS
"Font Software" refers to the set of files released by the Copyright
Holder(s) under this license and clearly marked as such.
This may include source files, build scripts and documentation.

"Reserved Font Name" refers to any names specified as such after the
copyright statement(s).

"Original Version" refers to the collection of Font Software components
as distributed by the Copyright Holder(s).

"Modified Version" refers to any derivative made by adding to, deleting,
or substituting ? in part or in whole ?
any of the components of the Original Version, by changing formats or
by porting the Font Software to a new environment.

"Author" refers to any designer, engineer, programmer, technical writer
or other person who contributed to the Font Software.


PERMISSION & CONDITIONS

Permission is hereby granted, free of charge, to any person obtaining a
copy of the Font Software, to use, study, copy, merge, embed, modify,
redistribute, and sell modified and unmodified copies of the Font
Software, subject to the following conditions:

1) Neither the Font Software nor any of its individual components,in
   Original or Modified Versions, may be sold by itself.

2) Original or Modified Versions of the Font Software may be bundled,
   redistributed and/or sold with any software, provided that each copy
   contains the above copyright notice and this license. These can be
   included either as stand-alone text files, human-readable headers or
   in the appropriate machine-readable metadata fields within text or
   binary files as long as those fields can be easily viewed by the user.

3) No Modified Version of the Font Software may use the Reserved Font
   Name(s) unless explicit written permission is granted by the
   corresponding Copyright Holder. This restriction only applies to the
   primary font name as presented to the users.

4) The name(s) of the Copyright Holder(s) or the Author(s) of the Font
   Software shall not be used to promote, endorse or advertise any
   Modified Version, except to acknowledge the contribution(s) of the
   Copyright Holder(s) and the Author(s) or with their explicit written
   permission.

5) The Font Software, modified or unmodified, in part or in whole, must
   be distributed entirely under this license, and must not be distributed
   under any other license. The requirement for fonts to remain under
   this license does not apply to any document created using the Font
   Software.



TERMINATION
This license becomes null and void if any of the above conditions are not met.



DISCLAIMER
THE FONT SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO ANY WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT
OF COPYRIGHT, PATENT, TRADEMARK, OR OTHER RIGHT.  IN NO EVENT SHALL THE
COPYRIGHT HOLDER BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
INCLUDING ANY GENERAL, SPECIAL, INDIRECT, INCIDENTAL, OR CONSEQUENTIAL
DAMAGES, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF THE USE OR INABILITY TO USE THE FONT SOFTWARE OR FROM OTHER
DEALINGS IN THE FONT SOFTWARE.
