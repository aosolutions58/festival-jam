@tool
extends EditorPlugin
## Zet de koppeling met Google in de Android-app. De bron staat in android_plugin/.

var _export := AndroidPart.new()


func _enter_tree() -> void:
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)


class AndroidPart extends EditorExportPlugin:
	func _get_name() -> String:
		return "Winkel"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return ["winkel/bin/winkel.aar"]

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		# Zelfde versies als in android_plugin/build.gradle.
		return ["com.google.android.gms:play-services-ads:25.6.0", "com.google.android.ump:user-messaging-platform:4.0.0",
			"com.android.billingclient:billing:9.2.1"]

	func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
		return """<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="%s" />\n""" % ProjectSettings.get_setting("winkel/admob_app")
