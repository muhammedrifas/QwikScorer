package app.crease.scorer;

import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import android.util.AtomicFile;
import java.io.File;
import java.io.FileNotFoundException;
import java.nio.charset.StandardCharsets;
import java.util.Iterator;
import org.json.JSONArray;
import org.json.JSONObject;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.StandardMethodCodec;

public final class MainActivity extends FlutterActivity {
    private static final class Archive extends SQLiteOpenHelper {
        Archive(Context context) { super(context, "crease.db", null, 1); }
        @Override public void onCreate(SQLiteDatabase db) {
            db.execSQL("CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, content TEXT NOT NULL)");
        }
        @Override public void onUpgrade(SQLiteDatabase db, int oldVersion, int newVersion) {
            throw new IllegalStateException("Unsupported archive format");
        }
        String read(String key) {
            // Substring reads keep long tournament archives and innings below CursorWindow limits.
            StringBuilder value = new StringBuilder();
            int offset = 1;
            while (true) {
                try (Cursor c = getReadableDatabase().rawQuery(
                        "SELECT substr(content, ?, 32000) FROM records WHERE id=?",
                        new String[]{Integer.toString(offset), key})) {
                    if (!c.moveToFirst()) return null;
                    String chunk = c.getString(0);
                    value.append(chunk);
                    int length = chunk.codePointCount(0,chunk.length());
                    if (length < 32000) return value.toString();
                    offset += length;
                }
            }
        }
        void change(JSONObject request) throws Exception {
            SQLiteDatabase db = getWritableDatabase();
            db.beginTransaction();
            try {
                JSONObject writes = request.getJSONObject("writes");
                Iterator<String> keys = writes.keys();
                while (keys.hasNext()) {
                    String key = keys.next();
                    ContentValues row = new ContentValues();
                    row.put("id",key);
                    row.put("content",writes.getString(key));
                    if (db.insertWithOnConflict("records",null,row,SQLiteDatabase.CONFLICT_REPLACE) < 0)
                        throw new IllegalStateException("Could not save record");
                }
                JSONArray deletes = request.getJSONArray("deletes");
                for (int i=0; i<deletes.length(); i++)
                    db.delete("records","id=?", new String[]{deletes.getString(i)});
                db.setTransactionSuccessful();
            } finally { db.endTransaction(); }
        }
    }
    @Override public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        Archive archive = new Archive(getApplicationContext());
        AtomicFile old = new AtomicFile(new File(getFilesDir(),"match-v1.json"));
        BinaryMessenger bus = engine.getDartExecutor().getBinaryMessenger();
        new MethodChannel(bus,"app.crease.scorer/match",StandardMethodCodec.INSTANCE,
                bus.makeBackgroundTaskQueue()).setMethodCallHandler((call,result) -> {
            try {
                switch (call.method) {
                    case "legacy":
                        try { result.success(new String(old.readFully(),StandardCharsets.UTF_8)); }
                        catch (FileNotFoundException missing) {
                            if (old.getBaseFile().exists()) throw missing;
                            result.success(null);
                        }
                        break;
                    case "readKey":
                        String key = (String)call.arguments;
                        String saved = archive.read(key);
                        if ("index".equals(key) && saved != null) old.delete();
                        result.success(saved);
                        break;
                    case "change":
                        archive.change(new JSONObject((String)call.arguments));
                        old.delete();
                        result.success(null);
                        break;
                    default: result.notImplemented();
                }
            } catch (Exception e) { result.error("local_storage",e.getClass().getSimpleName(),null); }
        });
    }
}
