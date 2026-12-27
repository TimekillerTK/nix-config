{pkgs ? import <nixpkgs> {}, ...}:
# Plasma Bigscreen, patched to pre-authorize the `plasma-bigscreen-swap-session`
# application ID for the XDG Remote Desktop portal.
#
# Upstream's `plasma-bigscreen-swap-session` script launches
# `plasma-bigscreen-inputhandler` as a child of the swap-session autostart unit,
# so xdg-desktop-portal derives the caller's app ID from the
# `app-plasma\x2dbigscreen\x2dswap\x2dsession@autostart.service` cgroup as
# `plasma-bigscreen-swap-session`.
#
# Bigscreen's own pre-authorization list in
# `inputhandler/xdgremotedesktopsystem.cpp` (`s_appIds`) only covers the
# input-handler identities (and the empty ID), so KDE's portal does not find a
# matching `kde-authorized` entry for the swap-session identity and shows the
# "Remote Control Requested" consent dialog on every login.
#
# This patch adds the missing ID so Bigscreen self-authorizes over D-Bus
# (`org.freedesktop.impl.portal.PermissionStore.SetPermission`) and no prompt is
# shown.
#
# Used by modules/users/kiosk.nix.
pkgs.kdePackages.plasma-bigscreen.overrideAttrs (old: {
  patches =
    (old.patches or [])
    ++ [
      ./0001-preauthorize-swap-session-appid.patch
    ];
})
