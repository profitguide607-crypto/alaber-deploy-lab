package com.alaber.app
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
object ChatDownloads {
 fun attach(context:Context,engine:FlutterEngine){MethodChannel(engine.dartExecutor.binaryMessenger,"alaber/chat_downloads").setMethodCallHandler { call,result ->
  try { val prefs=context.getSharedPreferences("alaber_chat_downloads",Context.MODE_PRIVATE)
   when(call.method){
    "save"->{if(Build.VERSION.SDK_INT<29){result.error("UNSUPPORTED","Use system share/save picker on this Android version",null);return@setMethodCallHandler}
      val bytes=call.argument<ByteArray>("bytes")?:throw IllegalArgumentException();if(bytes.size>26214400)throw IllegalArgumentException()
      val name=(call.argument<String>("name")?:"attachment").replace(Regex("[^a-zA-Z0-9._-]"),"_")
      val values=ContentValues().apply{put(MediaStore.Downloads.DISPLAY_NAME,"${System.currentTimeMillis()}-$name");put(MediaStore.Downloads.MIME_TYPE,call.argument<String>("mime")?:"application/octet-stream");put(MediaStore.Downloads.RELATIVE_PATH,Environment.DIRECTORY_DOWNLOADS+"/AlABER");put(MediaStore.Downloads.IS_PENDING,1)}
      val uri=context.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,values)?:throw IllegalStateException();try{context.contentResolver.openOutputStream(uri)?.use{it.write(bytes)}?:throw IllegalStateException();values.clear();values.put(MediaStore.Downloads.IS_PENDING,0);context.contentResolver.update(uri,values,null,null)}catch(e:Exception){context.contentResolver.delete(uri,null,null);throw e}
      val owned=prefs.getStringSet("owned",emptySet())!!.toMutableSet();owned.add(uri.toString());prefs.edit().putStringSet("owned",owned).apply();result.success(uri.toString())
    }
    "clear"->{var count=0;val keep=mutableSetOf<String>();for(text in prefs.getStringSet("owned",emptySet())!!){try{count+=context.contentResolver.delete(Uri.parse(text),null,null)}catch(e:Exception){keep.add(text)}};prefs.edit().putStringSet("owned",keep).apply();result.success(count)}
    else->result.notImplemented()
   }
  }catch(e:Exception){result.error("CHAT_DOWNLOAD_FAILED","Unable to save or remove the local copy",null)}
 }}
}
