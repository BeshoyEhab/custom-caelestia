hl.on("hyprland.start", function()
	-- 1. Environment first (portals, polkit, etc. depend on it)
	hl.exec_cmd(
		"systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE DISPLAY PATH"
			.. " && dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE DISPLAY"
			.. " && systemctl --user restart xdg-desktop-portal-hyprland xdg-desktop-portal"
	)

	-- 2. Shell (bar, launcher, lock, notifications, wallpaper)
	hl.exec_cmd("caelestia shell -d")

	-- 3. Keyring and idle
	-- hypridle only re-locks after resume; the shell owns the idle timeouts
	-- (Settings > Screen lock) and the hyprpolkitagent unit starts on its own.
	hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
	hl.exec_cmd("hypridle")

	-- 4. Video wallpapers
	-- mpvpaper is a separate process, so ask the shell to reconcile once the
	-- monitors exist. Covers the login race where the shell starts too early.
	hl.exec_cmd("sleep 8 && qs -c $qsConfig ipc call videoWallpaper restore")

	-- 5. Cursor
	hl.exec_cmd("hyprctl setcursor Bibata-Modern-Classic 24")
end)
