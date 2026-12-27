package ir.ead.taj;
import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.webkit.*;
import android.widget.Toast;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

public class MainActivity extends Activity {
 WebView web;
 ValueCallback<Uri[]> picker;
 String pending;
 @Override public void onCreate(Bundle state){
  super.onCreate(state);
  web=new WebView(this); setContentView(web);
  WebSettings s=web.getSettings();
  s.setJavaScriptEnabled(true); s.setDomStorageEnabled(true);
  s.setAllowFileAccess(false); s.setAllowContentAccess(false);
  web.setWebChromeClient(new WebChromeClient(){
   @Override public boolean onShowFileChooser(WebView v,ValueCallback<Uri[]> cb,FileChooserParams p){
    if(picker!=null) picker.onReceiveValue(null);
    picker=cb;
    try {startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"),1);}
    catch(Exception e){picker=null;return false;} return true;
   }
  });
  web.addJavascriptInterface(this,"TajFiles");
  web.setWebViewClient(new WebViewClient(){
   @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){return true;}
   @Override public void onPageFinished(WebView v,String url){
    v.evaluateJavascript("(()=>{const m=new Map(),u=URL.createObjectURL.bind(URL),r=URL.revokeObjectURL.bind(URL),c=HTMLAnchorElement.prototype.click; URL.createObjectURL=b=>{let k=u(b);m.set(k,b);return k};URL.revokeObjectURL=k=>{m.delete(k);r(k)};HTMLAnchorElement.prototype.click=function(){let b=m.get(this.href);if(!b||!this.download)return c.call(this);let n=this.download,f=new FileReader();f.onload=()=>TajFiles.save(n,f.result);f.readAsText(b)}})()",null);
   }
  });
  web.loadUrl("file:///android_asset/index.html");
 }
 @JavascriptInterface public void save(String name,String text){
  runOnUiThread(()->{
   if(pending!=null)return;
   pending=text;
   try{startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/json").putExtra(Intent.EXTRA_TITLE,name),2);}
   catch(Exception e){pending=null;error();}
  });
 }
 void error(){Toast.makeText(this,"ذخیره انجام نشد",Toast.LENGTH_LONG).show();}
 @Override protected void onActivityResult(int code,int result,Intent data){
  super.onActivityResult(code,result,data);
  Uri uri=result==RESULT_OK && data!=null?data.getData():null;
  if(code==1 && picker!=null){picker.onReceiveValue(uri==null?null:new Uri[]{uri}); picker=null;}
  if(code==2){String text=pending;pending=null;
   if(uri!=null && text!=null)try(OutputStream out=getContentResolver().openOutputStream(uri,"wt")){out.write(text.getBytes(StandardCharsets.UTF_8));}catch(Exception e){error();}
  }
 }
}
