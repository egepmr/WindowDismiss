# SPDX-License-Identifier: GPL-3.0-or-later
import os
stage = defines["stage"]
app = "WindowDismiss.app"
format = "UDZO"
files = [os.path.join(stage, name) for name in (app, "LICENSE.txt", "Source.zip")]
hide = ["LICENSE.txt", "Source.zip"]
symlinks = {"Applications": "/Applications"}
background = os.path.join(stage, "install.png")
window_rect = ((190, 160), (640, 456))
icon_size = 100
text_size = 13
icon_locations = {app: (166, 204), "Applications": (474, 204)}
