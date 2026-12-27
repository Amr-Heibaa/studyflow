package edu.miu.studyflow

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Android ended the app and creates it again with the intent that once
        // started it, perhaps a notification tapped long ago (SFP-34). A new
        // tap comes through onNewIntent.
        if (savedInstanceState != null) {
            intent = Intent(intent).setAction(Intent.ACTION_MAIN)
        }
        super.onCreate(savedInstanceState)
    }
}
