@tool
extends EditorPlugin
## An export leaves out the source of an imported file and keeps only the imported result. The HUD reads mod
## icons as SVG text (HudStyle.icon rasterises them itself, so they stay sharp), so this adds the sources. It also
## adds the mod template, which --new-mod copies and the editor otherwise ignores.

var _export := RawFiles.new()


func _enter_tree() -> void:
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)


class RawFiles extends EditorExportPlugin:
	func _get_name() -> String:
		return "ExportRawFiles"

	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		for file in ModScaffold.files_of(ModScaffold.TEMPLATE):
			var path := ModScaffold.TEMPLATE.path_join(file)
			add_file(path, FileAccess.get_file_as_bytes(path), false)

	func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
		if path.begins_with("res://mods/") and path.get_extension() == "svg":
			add_file(path, FileAccess.get_file_as_bytes(path), false)
