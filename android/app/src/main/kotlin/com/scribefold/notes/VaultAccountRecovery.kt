package com.scribefold.notes

import android.util.Base64
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.security.MessageDigest
import java.io.IOException

/** Stable diagnostic code only; credentials and response bodies never reach UI. */
class VaultRecoveryFailure(val code: String) : IllegalStateException("Secure recovery failed ($code)")

/** Direct authenticated HTTPS deliberately bypasses Firestore's disk cache.
 * Raw recovery keys stay on the native worker, never in Dart or the notes file. */
class VaultAccountRecovery(private val transport: ((String,String,String,JSONObject?) -> Pair<Int,JSONObject?>)? = null) {
    companion object {
        fun epochId(salt: ByteArray) = MessageDigest.getInstance("SHA-256").digest(salt).joinToString("") { "%02x".format(it) }
    }
    private fun encode(bytes: ByteArray) = Base64.encodeToString(bytes,Base64.NO_WRAP)
    private fun segment(value: String) = URLEncoder.encode(value,"UTF-8").replace("+","%20")
    private fun endpoint(project: String, uid: String, noteId: String, salt: ByteArray): String {
        require(project.matches(Regex("[a-z][a-z0-9-]{4,62}")))
        require(uid.matches(Regex("[A-Za-z0-9_-]{1,128}")) && noteId.length in 1..80 && salt.size==16)
        return "https://firestore.googleapis.com/v1/projects/$project/databases/(default)/documents/users/${segment(uid)}/notes/${segment(noteId)}/recovery/${epochId(salt)}"
    }
    private fun request(method: String, url: String, token: String, body: JSONObject? = null): Pair<Int,JSONObject?> {
        require(token.length in 20..16384 && !token.contains('\n') && !token.contains('\r'))
        transport?.let { return it(method,url,token,body) }
        val connection = URL(url).openConnection() as HttpURLConnection
        try {
            connection.requestMethod = method; connection.instanceFollowRedirects = false
            connection.connectTimeout=15000; connection.readTimeout=15000; connection.useCaches=false
            connection.setRequestProperty("Authorization","Bearer $token")
            connection.setRequestProperty("Cache-Control","no-store")
            if (body!=null) {
                connection.doOutput=true; connection.setRequestProperty("Content-Type","application/json")
                connection.outputStream.use { it.write(body.toString().toByteArray()) }
            }
            val status=connection.responseCode
            if (status !in 200..299) return status to null
            val bytes=connection.inputStream.use { input ->
                val output=java.io.ByteArrayOutputStream()
                val buffer=ByteArray(1024)
                while(true) { val n=input.read(buffer); if(n<0) break; require(output.size()+n<=8192); output.write(buffer,0,n) }
                output.toByteArray()
            }
            require(bytes.size<=8192)
            return status to if(bytes.isEmpty()) null else JSONObject(String(bytes,Charsets.UTF_8))
        } catch (_: IOException) {
            throw VaultRecoveryFailure("recovery_network")
        } finally { connection.disconnect() }
    }
    private fun httpFailure(status: Int) = VaultRecoveryFailure(
        if (status in 500..599 || status == 408 || status == 429) "recovery_network"
        else "recovery_http_$status"
    )
    fun backup(project: String, uid: String, noteId: String, salt: ByteArray, token: String, raw: ByteArray) {
        require(raw.size==32)
        val fields=JSONObject().put("version",JSONObject().put("integerValue","1"))
        for ((name,value) in mapOf("ownerUid" to uid,"noteId" to noteId,"epoch" to encode(salt),"key" to encode(raw))) fields.put(name,JSONObject().put("stringValue",value))
        endpoint(project,uid,noteId,salt) // Validate before sending any credential.
        val name="projects/$project/databases/(default)/documents/users/$uid/notes/$noteId/recovery/${epochId(salt)}"
        val write=JSONObject().put("update",JSONObject().put("name",name).put("fields",fields))
            .put("currentDocument",JSONObject().put("exists",false))
        // POST commit works on every supported Android API; URLConnection's
        // PATCH support varies. The create precondition keeps backups immutable.
        val result=request("POST","https://firestore.googleapis.com/v1/projects/$project/databases/(default)/documents:commit",token,
            JSONObject().put("writes",org.json.JSONArray().put(write)))
        if (result.first !in 200..299 && result.first !in listOf(400,409,412)) throw httpFailure(result.first)
        // A successful write is not enough: verify the server's immutable record.
        val recovered=try { recover(project,uid,noteId,salt,token) } catch (failure: VaultRecoveryFailure) {
            if (result.first !in 200..299 && failure.code == "recovery_http_404") throw httpFailure(result.first)
            throw failure
        }
        try { if (!MessageDigest.isEqual(raw,recovered)) throw VaultRecoveryFailure("recovery_integrity") } finally { recovered.fill(0) }
    }
    fun recover(project: String, uid: String, noteId: String, salt: ByteArray, token: String): ByteArray {
        val result=request("GET",endpoint(project,uid,noteId,salt),token)
        if (result.first != 200) throw httpFailure(result.first)
        val fields=requireNotNull(result.second).getJSONObject("fields")
        fun text(name: String)=fields.getJSONObject(name).getString("stringValue")
        require(fields.getJSONObject("version").getString("integerValue")=="1" && text("ownerUid")==uid && text("noteId")==noteId && text("epoch")==encode(salt))
        val bytes=Base64.decode(text("key"),Base64.NO_WRAP)
        require(bytes.size==32)
        return bytes
    }
}
