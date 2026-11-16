@tool
extends EditorPlugin
## Packages the MahasigmaServices AAR (built from native/android) into Android exports.

var exporter: ServicesExport


func _enter_tree() -> void:
	exporter = ServicesExport.new()
	add_export_plugin(exporter)


func _exit_tree() -> void:
	remove_export_plugin(exporter)


class ServicesExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "MahasigmaServices"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
		return PackedStringArray(["res://addons/mahasigma_services/bin/MahasigmaServices-%s.aar" % ("debug" if debug else "release")])

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		var deps := PackedStringArray(["androidx.core:core:1.13.1", "com.google.android.play:review:2.0.2", "com.google.android.play:app-update:2.1.0"])
		var services: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/mobile_services.json"))
		if services is Dictionary:
			if bool(services.get("push_enabled", false)):
				deps.append("com.google.firebase:firebase-messaging:25.1.3")
			if String(services.get("games_app_id", "")).strip_edges().is_valid_int():
				deps.append("com.google.android.gms:play-services-games-v2:21.0.0")
		return deps
