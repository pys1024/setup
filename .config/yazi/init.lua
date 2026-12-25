require("yaziline"):setup {
	separator_style = "curvy",
	select_symbol = "",
	yank_symbol = "󰆐",
	filename_max_length = 24, -- trim when filename > 24
	filename_trim_length = 6, -- trim 6 chars from both ends
	default_files_color = "#9aa5ce",
	selected_files_color = "#f1fa8c",
	yanked_files_color = "#50fa7b",
	cut_files_color = "#ff6e6e",
}
require("starship"):setup {
	config_file = "~/.config/yazi/starship.toml",
}
require("git"):setup {}

Status:children_add(function()
	local h = cx.active.current.hovered
	if h == nil or ya.target_family() ~= "unix" then
		return ui.Line {}
	end

	return ui.Line {
		ui.Span(ya.user_name(h.cha.uid) or tostring(h.cha.uid)):fg("#9aa5ce"),
		ui.Span(":"):fg("#5a6382"),
		ui.Span(ya.group_name(h.cha.gid) or tostring(h.cha.gid)):fg("#9aa5ce"),
		ui.Span(" "),
	}
end, 500, Status.RIGHT)

require("yamb"):setup {
	cli = "fzf",
}
