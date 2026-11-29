class_name ShareApk
extends RefCounted
## «Compartir con un amigo» (solo Android): copia el APK instalado a la carpeta del juego y
## abre WhatsApp con el archivo listo para enviar. Si no hay WhatsApp, abre el menú de
## compartir de Android. Ver docs/GDD.md, «Compartir el juego».
##
## Sin plugins: usa JavaClassWrapper y el FileProvider que ya trae la plantilla de Godot
## (autoridad «<paquete>.fileprovider», que cubre la carpeta user://). Solo se llaman métodos
## (no constructores de Java), que es lo que JavaClassWrapper admite con seguridad.

const FILE_NAME := "Pawtners.apk"
const APK_TYPE := "application/vnd.android.package-archive"
const WHATSAPP := "com.whatsapp"
const MESSAGE := "¡Juega Pawtners conmigo! Instala el APK y únete a mi sala en «Multijugador» (misma red Wi‑Fi)."
## Permiso de lectura temporal para la app que recibe el archivo.
const FLAG_GRANT_READ_URI_PERMISSION := 1
const FLAG_ACTIVITY_NEW_TASK := 0x10000000


static func is_available() -> bool:
	return OS.get_name() == "Android" and Engine.has_singleton("AndroidRuntime")


## Abre WhatsApp (o el menú de compartir) con el APK. Devuelve "" si se abrió, o el motivo
## del error para mostrarlo.
static func share() -> String:
	if not is_available():
		return "Compartir solo está disponible en Android."
	var runtime: Object = Engine.get_singleton("AndroidRuntime")
	var activity: Object = runtime.call("getActivity")
	if activity == null:
		return "No se pudo abrir el menú de compartir."

	# 1. Copia del APK instalado a user:// (el FileProvider no puede servir el original).
	# Se copia con Java: el sistema de archivos de Godot en Android no puede leer el APK
	# instalado. Files.copy(Path, OutputStream) evita constructores y argumentos variables.
	var source: String = activity.call("getPackageCodePath")
	var uri_class := JavaClassWrapper.wrap("java.net.URI")
	var paths := JavaClassWrapper.wrap("java.nio.file.Paths")
	var files := JavaClassWrapper.wrap("java.nio.file.Files")
	var out: Object = activity.call("openFileOutput", FILE_NAME, 0)
	if uri_class == null or paths == null or files == null or out == null:
		return "No se pudo preparar el archivo para compartir."
	var source_path: Object = paths.call("get", uri_class.call("create", "file://" + source))
	files.call("copy", source_path, out)
	out.call("close")
	var copy_error: Object = JavaClassWrapper.get_exception()
	if copy_error:
		push_warning("ShareApk: %s" % copy_error.call("toString"))
		return "No se pudo preparar el archivo para compartir."

	# 2. Enlace content:// que otra app puede leer.
	var file: Object = activity.call("getFileStreamPath", FILE_NAME)
	var provider := JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	var authority: String = str(activity.call("getPackageName")) + ".fileprovider"
	var uri: Object = provider.call("getUriForFile", activity, authority, file) if provider else null
	if uri == null:
		return "No se pudo preparar el archivo para compartir."

	# 3. Intent de envío, directo a WhatsApp; si no está, menú de compartir.
	var intent_class := JavaClassWrapper.wrap("android.content.Intent")
	var spec := "intent:#Intent;action=android.intent.action.SEND;type=%s;end" % APK_TYPE
	var intent: Object = intent_class.call("parseUri", spec, 0)
	if intent == null:
		return "No se pudo abrir el menú de compartir."
	intent.call("putExtra", "android.intent.extra.STREAM", uri)
	intent.call("putExtra", "android.intent.extra.TEXT", MESSAGE)
	intent.call("addFlags", FLAG_GRANT_READ_URI_PERMISSION | FLAG_ACTIVITY_NEW_TASK)
	# Se intenta WhatsApp directamente (desde Android 11 no se puede preguntar si está
	# instalado sin declararlo en el manifiesto); si falla, menú de compartir.
	intent.call("setPackage", WHATSAPP)
	activity.call("startActivity", intent)
	var error: Object = JavaClassWrapper.get_exception()
	if error == null:
		return ""
	print("ShareApk: sin WhatsApp (%s), menú de compartir" % error.call("toString"))
	intent.call("setPackage", null)
	var chooser: Object = intent_class.call("createChooser", intent, "Compartir Pawtners")
	chooser.call("addFlags", FLAG_GRANT_READ_URI_PERMISSION | FLAG_ACTIVITY_NEW_TASK)
	activity.call("startActivity", chooser)
	error = JavaClassWrapper.get_exception()
	if error:
		push_warning("ShareApk: %s" % error.call("toString"))
		return "No se pudo abrir el menú de compartir."
	return ""
