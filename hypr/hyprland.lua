require("configs.import")
hl.monitor({
	output = SCREEN_2,
	mode = "1920x1080@144",
	position = "1920x0",
	scale = 1,
})

hl.monitor({
	output = SCREEN_1,
	mode = "1920x1080@100",
	position = "0x0",
	scale = 1,
})
hl.config({
	-- dwindle = {
	-- 	preserve_split = true,
	-- },
	master = {
		new_status = "master",
	},
	misc = {
		animate_manual_resizes = false,
		force_default_wallpaper = 0,
		disable_hyprland_logo = false,
		-- focus_on_activate = false,
	},
	input = {
		kb_layout = "us",
		repeat_rate = 190,
		repeat_delay = 200,
		follow_mouse = 1,
		sensitivity = 1,
		touchpad = {
			natural_scroll = false,
		},
	},
	-- plugin = {},
	cursor = {
		no_hardware_cursors = true,
		hide_on_key_press = true,
		-- no_warps = true,
	},
	decoration = {
		wobble = {
			enabled = true,
			stiffness = 200,
			damping = 17,
			mass = 1,
			intensity = 1.0,
			mesh = 32,
		},
		-- motion_blur = {
		-- 	enabled = true,
		-- 	samples = 7,
		-- },
		-- 	blur = {
		-- 		water = {
		-- 			damping = 1,
		-- 			duration = 60,
		-- 			radius = 1000,
		-- 			speed = 9,
		-- 		},
		-- 	},
	},
})

------------------
---- GESTURES ----
------------------
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

------------------
---- DEVICES -----
------------------
hl.device({
	name = "epic-mouse-v1",
	sensitivity = 0,
})

hl.permission({
	binary = "/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland",
	type = "screencopy",
	mode = "allow",
})
