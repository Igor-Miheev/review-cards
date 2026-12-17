package com.mikheev.reviewcards;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.os.Build;
import android.view.View;
import android.webkit.JavascriptInterface;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;
import org.xmlpull.v1.XmlPullParser;

import java.io.BufferedInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.util.ArrayList;
import java.util.List;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

public class MainActivity extends Activity {
    private static final int REQ_PICK_DOCX = 4107;
    private static final String PREFS = "review_cards";
    private static final String KEY_CARDS = "imported_cards_json";

    private WebView webView;

    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface", "Deprecated"})
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        getWindow().setStatusBarColor(Color.rgb(246, 244, 255));
        getWindow().setNavigationBarColor(Color.WHITE);
        if (Build.VERSION.SDK_INT >= 23) {
            getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR);
        }

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.rgb(246, 244, 255));
        root.setLayoutParams(new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT));

        webView = new WebView(this);
        webView.setBackgroundColor(Color.rgb(246, 244, 255));
        webView.setLayoutParams(new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT));

        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(true);
        s.setAllowContentAccess(true);
        s.setTextZoom(100);
        s.setSupportZoom(false);
        s.setBuiltInZoomControls(false);

        webView.setWebViewClient(new WebViewClient());
        webView.addJavascriptInterface(new Bridge(), "Android");
        root.addView(webView);
        setContentView(root);
        webView.loadUrl("file:///android_asset/index.html");
    }

    private class Bridge {
        @JavascriptInterface
        public String loadCards() {
            SharedPreferences p = getSharedPreferences(PREFS, Context.MODE_PRIVATE);
            return p.getString(KEY_CARDS, null);
        }

        @JavascriptInterface
        public void saveCards(String json) {
            getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .edit().putString(KEY_CARDS, json).apply();
        }

        @JavascriptInterface
        public void resetCards() {
            getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .edit().remove(KEY_CARDS).apply();
        }

        @JavascriptInterface
        public void importDocx() {
            runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    openDocxPicker();
                }
            });
        }

        @JavascriptInterface
        public String getPlatform() {
            return "android";
        }
    }

    private void openDocxPicker() {
        Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        intent.addCategory(Intent.CATEGORY_OPENABLE);
        intent.setType("*/*");
        intent.putExtra(Intent.EXTRA_MIME_TYPES, new String[]{
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                "application/msword",
                "application/octet-stream"
        });
        try {
            startActivityForResult(intent, REQ_PICK_DOCX);
        } catch (ActivityNotFoundException e) {
            toast("Не найден файловый менеджер для выбора документа");
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != REQ_PICK_DOCX) {
            return;
        }
        if (resultCode != RESULT_OK || data == null) {
            webView.evaluateJavascript(
                    "window.onImportCancelled && window.onImportCancelled();", null);
            return;
        }
        final Uri uri = data.getData();
        if (uri == null) return;
        toast("Читаю документ…");
        new Thread(new Runnable() {
            @Override
            public void run() {
                try {
                    final String json = parseDocx(uri);
                    getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                            .edit().putString(KEY_CARDS, json).apply();
                    runOnUiThread(new Runnable() {
                        @Override
                        public void run() {
                            webView.evaluateJavascript(
                                    "window.onCardsImported(" + json + ");", null);
                        }
                    });
                } catch (final Exception e) {
                    final String msg = e.getMessage() == null
                            ? "Не удалось прочитать документ"
                            : e.getMessage();
                    runOnUiThread(new Runnable() {
                        @Override
                        public void run() {
                            webView.evaluateJavascript(
                                    "window.onImportError(" + JSONObject.quote(msg) + ");", null);
                        }
                    });
                }
            }
        }).start();
    }

    private String parseDocx(Uri uri) throws Exception {
        InputStream raw = getContentResolver().openInputStream(uri);
        if (raw == null) throw new IOException("Не удалось открыть файл");
        ZipInputStream zis = new ZipInputStream(new BufferedInputStream(raw));
        try {
            ZipEntry entry;
            while ((entry = zis.getNextEntry()) != null) {
                if ("word/document.xml".equals(entry.getName())) {
                    return parseDocumentXml(zis);
                }
            }
        } finally {
            try { zis.close(); } catch (Exception ignored) { }
        }
        throw new IOException("Это не документ Word (.docx): не найден word/document.xml");
    }

    private static String localName(String name) {
        if (name == null) return "";
        int i = name.indexOf(':');
        return i >= 0 ? name.substring(i + 1) : name;
    }

    private static String clean(String s) {
        return s.replace('\u00a0', ' ').replaceAll("\\s+", " ").trim();
    }

    private String parseDocumentXml(InputStream in) throws Exception {
        XmlPullParser parser = android.util.Xml.newPullParser();
        parser.setInput(new InputStreamReader(in, "UTF-8"));

        List<String[]> rows = new ArrayList<String[]>();
        List<String> row = null;
        StringBuilder cell = null;
        boolean inCell = false;
        boolean capture = false;

        int event = parser.getEventType();
        while (event != XmlPullParser.END_DOCUMENT) {
            if (event == XmlPullParser.START_TAG) {
                String n = localName(parser.getName());
                if ("tr".equals(n)) {
                    row = new ArrayList<String>();
                } else if ("tc".equals(n)) {
                    cell = new StringBuilder();
                    inCell = true;
                } else if ("t".equals(n) && inCell) {
                    capture = true;
                }
            } else if (event == XmlPullParser.TEXT) {
                if (capture && cell != null) cell.append(parser.getText());
            } else if (event == XmlPullParser.END_TAG) {
                String n = localName(parser.getName());
                if ("t".equals(n)) {
                    capture = false;
                } else if ("p".equals(n)) {
                    if (inCell && cell != null && cell.length() > 0) cell.append('\n');
                } else if ("tc".equals(n)) {
                    if (row != null) row.add(cell == null ? "" : cell.toString());
                    inCell = false;
                    cell = null;
                    capture = false;
                } else if ("tr".equals(n)) {
                    if (row != null && row.size() >= 5) {
                        rows.add(row.toArray(new String[row.size()]));
                    }
                    row = null;
                }
            }
            event = parser.next();
        }

        JSONArray cards = new JSONArray();
        for (String[] r : rows) {
            String number = clean(r[0]);
            String en = clean(r[1]);
            String ru = clean(r[2]);
            String defEn = clean(r[3]);
            String defRu = clean(r[4]);
            if (en.length() == 0 || ru.length() == 0) continue;
            if ("\u2116".equals(number)) continue;
            if ("\u0421\u043b\u043e\u0432\u043e".equals(en) && "\u041f\u0435\u0440\u0435\u0432\u043e\u0434".equals(ru)) continue;
            JSONObject o = new JSONObject();
            o.put("id", cards.length() + 1);
            o.put("en", en);
            o.put("ru", ru);
            o.put("defEn", defEn);
            o.put("defRu", defRu);
            cards.put(o);
        }
        if (cards.length() == 0) {
            throw new IOException("В документе не найдена таблица из 5 колонок: №, Слово, Перевод, Определение на английском, Определение на русском");
        }
        return cards.toString();
    }

    private void toast(final String text) {
        runOnUiThread(new Runnable() {
            @Override
            public void run() {
                Toast.makeText(MainActivity.this, text, Toast.LENGTH_SHORT).show();
            }
        });
    }

    @Override
    protected void onDestroy() {
        if (webView != null) {
            webView.destroy();
        }
        super.onDestroy();
    }
}