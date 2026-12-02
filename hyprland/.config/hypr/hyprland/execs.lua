hl.on("hyprland.start", function()
	-- 1. Environment first (portals, polkit, etc. depend on it)
	hl.exec_cmd(
		"systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE DISPLAY PATH"
			.. " && dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE DISPLAY"
			.. " && systemctl --user restart xdg-desktop-portal-hyprland xdg-desktop-portal"
	)

	-- 2. Shell (bar, launcher, lock, notifications, wallpaper)
	hl.exec_cmd("caelestia shell -d")

	-- 3. Core components
	hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
	hl.exec_cmd("hypridle") -- skip if Caelestia's idle handling is enough
	hl.exec_cmd("systemctl --user start hyprpolkitagent.service")

	-- 4. Clipboard history (used by `caelestia clipboard`)
	hl.exec_cmd("wl-paste --type text --watch cliphist store")
	hl.exec_cmd("wl-paste --type image --watch cliphist store")

	-- 5. Cursor
	hl.exec_cmd("hyprctl setcursor Bibata-Modern-Classic 24")
end)
