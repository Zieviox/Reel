package dev.zieviox.reel;

import android.Manifest;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.Settings;

import org.libsdl.app.SDLActivity;

// Reel on Android: SDL's activity, with Reel's libraries, its entry
// point, the pack the person opened, and storage access for /sdcard/Reel.
public class ReelActivity extends SDLActivity {
    private boolean asked = false;

    @Override
    protected String[] getLibraries() {
        return new String[] {"SDL3", "SDL3_ttf", "main"};
    }

    // The vendor bindings already declare SDL_main, so Reel's entry point
    // has its own name (android/entry/entry.odin).
    @Override
    protected String getMainFunction() {
        return "reel_main";
    }

    // A .reelpack opened from a file manager: its content:// address.
    @Override
    protected String[] getArguments() {
        Intent intent = getIntent();
        Uri data = intent == null ? null : intent.getData();
        return data == null ? new String[0] : new String[] {data.toString()};
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        storageAsk();
    }

    // Back from the settings page without access: ask again (Reel keeps
    // every project in /sdcard/Reel).
    @Override
    protected void onResume() {
        super.onResume();
        if (asked && !storageAllowed()) {
            storageAsk();
        }
    }

    // Reel starts only once it can read /sdcard/Reel. SDL runs this on
    // its own thread, so waiting here does not stop the screen.
    @Override
    protected void main() {
        while (!storageAllowed()) {
            try {
                Thread.sleep(250);
            } catch (InterruptedException e) {
                return;
            }
        }
        super.main();
    }

    private boolean storageAllowed() {
        if (Build.VERSION.SDK_INT >= 30) {
            return Environment.isExternalStorageManager();
        }
        return checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE)
            == PackageManager.PERMISSION_GRANTED;
    }

    private void storageAsk() {
        if (storageAllowed()) {
            return;
        }
        asked = true;
        if (Build.VERSION.SDK_INT >= 30) {
            Uri uri = Uri.parse("package:" + getPackageName());
            startActivity(new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, uri));
            return;
        }
        requestPermissions(new String[] {
            Manifest.permission.READ_EXTERNAL_STORAGE,
            Manifest.permission.WRITE_EXTERNAL_STORAGE,
        }, 1);
    }
}
