package cn.qingzhang.app;

import static android.hardware.biometrics.BiometricManager.Authenticators.*;

import android.app.*;
import android.content.*;
import android.database.Cursor;
import android.graphics.*;
import android.hardware.biometrics.*;
import android.net.Uri;
import android.os.*;
import android.provider.OpenableColumns;
import android.security.keystore.*;
import android.util.*;
import android.view.*;
import android.widget.*;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.*;
import java.util.concurrent.*;
import javax.crypto.*;
import javax.crypto.spec.*;

public class MainActivity extends FlutterActivity {
  private SharedPreferences prefs;
  private View cover;
  private boolean asking;
  private MethodChannel.Result result;
  private MethodCall call;
  private final ExecutorService worker = Executors.newSingleThreadExecutor();
  static final String EMPTY = "{\"version\":1,\"people\":[],\"entries\":[],\"days\":30}";
  static final int AUTH = BIOMETRIC_STRONG | DEVICE_CREDENTIAL;
  static final int PICK = 98;
  static final String XLS = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

  @Override
  public void onCreate(Bundle state) {
    prefs = Summary.prefs(this);
    super.onCreate(state);
    if (prefs.getBoolean("lock", false)) shield();
  }

  private void shield() {
    getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
    if (cover != null) return;
    FrameLayout v = new FrameLayout(this);
    v.setBackgroundColor(
        Build.VERSION.SDK_INT >= 31 && prefs.getBoolean("monet", true)
            ? getColor(android.R.color.system_accent1_900)
            : Color.rgb(0, 63, 52));
    v.setClickable(true);
    v.setFocusableInTouchMode(true);
    Button btn = new Button(this);
    btn.setText("解锁轻账");
    btn.setOnClickListener(x -> authenticate(null));
    v.addView(btn, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
    ViewGroup content = findViewById(android.R.id.content);
    content
        .getChildAt(0)
        .setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
    addContentView(v, new ViewGroup.LayoutParams(-1, -1));
    cover = v;
    v.requestFocus();
  }

  private void authenticate(Boolean setting) {
    if (asking) return;
    if (getSystemService(BiometricManager.class).canAuthenticate(AUTH)
        != BiometricManager.BIOMETRIC_SUCCESS) {
      if (setting != null) fail("请先设置系统锁屏密码");
      return;
    }
    asking = true;
    new BiometricPrompt.Builder(this)
        .setTitle("验证身份")
        .setAllowedAuthenticators(AUTH)
        .build()
        .authenticate(
            new CancellationSignal(),
            getMainExecutor(),
            new BiometricPrompt.AuthenticationCallback() {
              @Override
              public void onAuthenticationError(int n, CharSequence reason) {
                asking = false;
                if (setting != null) finishResult(null);
              }

              @Override
              public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult a) {
                asking = false;
                if (setting != null) {
                  prefs.edit().putBoolean("lock", setting).apply();
                  Summary.update(MainActivity.this);
                  finishResult(setting);
                }
                if (prefs.getBoolean("lock", false))
                  getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
                else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE);
                if (cover != null) {
                  ViewGroup g = (ViewGroup) cover.getParent();
                  g.removeView(cover);
                  cover = null;
                  g.getChildAt(0)
                      .setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
                }
              }
            });
  }

  @Override
  protected void onStop() {
    if (prefs.getBoolean("lock", false)) shield();
    super.onStop();
  }

  @Override
  protected void onResume() {
    super.onResume();
    if (cover != null && !asking) authenticate(null);
  }

  @Override
  public void configureFlutterEngine(FlutterEngine engine) {
    new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "qing/local")
        .setMethodCallHandler(
            (c, r) -> {
              if (c.method.equals("widgetCount")) {
                prefs.edit().putInt("count", (Integer) c.arguments).apply();
                Summary.paintWidget(this);
                r.success(true);
                return;
              }
              if (c.method.equals("pin")) {
                android.appwidget.AppWidgetManager wm =
                    android.appwidget.AppWidgetManager.getInstance(this);
                try {
                  r.success(
                      wm.isRequestPinAppWidgetSupported()
                          && wm.requestPinAppWidget(
                              new ComponentName(this, Summary.class), null, null));
                } catch (Exception e) {
                  r.success(false);
                }
                return;
              }
              if (c.method.equals("palette")) {
                if (c.arguments instanceof Map) {
                  Map<?, ?> diff = (Map<?, ?>) c.arguments;
                  SharedPreferences.Editor change = prefs.edit();
                  for (Map.Entry<?, ?> item : diff.entrySet()) {
                    String key = (String) item.getKey();
                    Object value = item.getValue();
                    if (value instanceof Integer) change.putInt(key, (Integer) value);
                    else if (value instanceof Boolean) change.putBoolean(key, (Boolean) value);
                    else if (value instanceof String) change.putString(key, (String) value);
                  }
                  change.apply();
                  if (diff.containsKey("hour")) Summary.update(this);
                }
                Map<String, Object> info = new HashMap<>();
                Map<String, Object> options = new HashMap<>();
                for (String key :
                    new String[] {
                      "monet",
                      "mode",
                      "hue",
                      "compact",
                      "avatars",
                      "sort",
                      "breakdown",
                      "mask",
                      "widgetPeople",
                      "quickType",
                      "amounts",
                      "hour"
                    }) {
                  if (prefs.contains(key)) options.put(key, prefs.getAll().get(key));
                }
                info.put("options", options);
                Summary.paintWidget(this);
                if (Build.VERSION.SDK_INT >= 31) {
                  try {
                    int[] ids = {
                      android.R.color.system_accent1_0,
                      android.R.color.system_accent1_10,
                      android.R.color.system_accent1_50,
                      android.R.color.system_accent1_100,
                      android.R.color.system_accent1_200,
                      android.R.color.system_accent1_300,
                      android.R.color.system_accent1_400,
                      android.R.color.system_accent1_500,
                      android.R.color.system_accent1_600,
                      android.R.color.system_accent1_700,
                      android.R.color.system_accent1_800,
                      android.R.color.system_accent1_900,
                      android.R.color.system_accent1_1000,
                      android.R.color.system_accent2_0,
                      android.R.color.system_accent2_10,
                      android.R.color.system_accent2_50,
                      android.R.color.system_accent2_100,
                      android.R.color.system_accent2_200,
                      android.R.color.system_accent2_300,
                      android.R.color.system_accent2_400,
                      android.R.color.system_accent2_500,
                      android.R.color.system_accent2_600,
                      android.R.color.system_accent2_700,
                      android.R.color.system_accent2_800,
                      android.R.color.system_accent2_900,
                      android.R.color.system_accent2_1000,
                      android.R.color.system_accent3_0,
                      android.R.color.system_accent3_10,
                      android.R.color.system_accent3_50,
                      android.R.color.system_accent3_100,
                      android.R.color.system_accent3_200,
                      android.R.color.system_accent3_300,
                      android.R.color.system_accent3_400,
                      android.R.color.system_accent3_500,
                      android.R.color.system_accent3_600,
                      android.R.color.system_accent3_700,
                      android.R.color.system_accent3_800,
                      android.R.color.system_accent3_900,
                      android.R.color.system_accent3_1000,
                      android.R.color.system_neutral1_0,
                      android.R.color.system_neutral1_10,
                      android.R.color.system_neutral1_50,
                      android.R.color.system_neutral1_100,
                      android.R.color.system_neutral1_200,
                      android.R.color.system_neutral1_300,
                      android.R.color.system_neutral1_400,
                      android.R.color.system_neutral1_500,
                      android.R.color.system_neutral1_600,
                      android.R.color.system_neutral1_700,
                      android.R.color.system_neutral1_800,
                      android.R.color.system_neutral1_900,
                      android.R.color.system_neutral1_1000,
                      android.R.color.system_neutral2_0,
                      android.R.color.system_neutral2_10,
                      android.R.color.system_neutral2_50,
                      android.R.color.system_neutral2_100,
                      android.R.color.system_neutral2_200,
                      android.R.color.system_neutral2_300,
                      android.R.color.system_neutral2_400,
                      android.R.color.system_neutral2_500,
                      android.R.color.system_neutral2_600,
                      android.R.color.system_neutral2_700,
                      android.R.color.system_neutral2_800,
                      android.R.color.system_neutral2_900,
                      android.R.color.system_neutral2_1000
                    };
                    List<Integer> values = new ArrayList<>();
                    for (int resource : ids) values.add(getColor(resource));
                    info.put("tones", values);
                  } catch (android.content.res.Resources.NotFoundException ignored) {
                  }
                }
                r.success(info);
                return;
              }
              if (result != null) {
                r.error("busy", "请稍后再试", null);
                return;
              }
              result = r;
              call = c;
              try {
                switch (c.method) {
                  case "lock":
                    authenticate((Boolean) c.arguments);
                    break;
                  case "notify":
                    if ((boolean) c.arguments
                        && Build.VERSION.SDK_INT >= 33
                        && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != 0)
                      requestPermissions(
                          new String[] {"android.permission.POST_NOTIFICATIONS"}, 124);
                    else notifications((boolean) c.arguments);
                    break;
                  case "scanNote":
                  case "noteText":
                  case "attach":
                  case "restore":
                  case "excel":
                  case "backup":
                    boolean save = c.method.equals("backup") || c.method.equals("excel");
                    Intent pick =
                        new Intent(
                                save ? Intent.ACTION_CREATE_DOCUMENT : Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE);
                    pick.setType(
                        save
                            ? (c.method.equals("excel") ? XLS : "application/octet-stream")
                            : (c.method.equals("noteText") ? "text/*" : "*/*"));
                    if (c.method.equals("scanNote")) pick.setType("image/*");
                    if (save)
                      pick.putExtra(
                          Intent.EXTRA_TITLE,
                          "轻账-"
                              + java.time.LocalDate.now()
                              + (c.method.equals("excel") ? ".xlsx" : ".qz"));
                    startActivityForResult(pick, PICK);
                    break;
                  default:
                    process(c, null);
                }
              } catch (Exception e) {
                fail("设备不支持此操作");
              }
            });
  }

  void notifications(boolean v) {
    prefs.edit().putBoolean("notify", v).apply();
    Summary.update(this);
    finishResult(v);
  }

  @Override
  public void onRequestPermissionsResult(int code, String[] perms, int[] grants) {
    super.onRequestPermissionsResult(code, perms, grants);
    if (code == 124 && result != null) notifications(grants.length > 0 && grants[0] == 0);
  }

  @Override
  protected void onActivityResult(int code, int status, Intent data) {
    super.onActivityResult(code, status, data);
    if (code != PICK || result == null) return;
    if (status != RESULT_OK || data == null || data.getData() == null) {
      finishResult(null);
      return;
    }
    process(call, data.getData());
  }

  void finishResult(Object v) {
    MethodChannel.Result r = result;
    result = null;
    call = null;
    if (r != null) r.success(v);
  }

  void fail(String s) {
    MethodChannel.Result r = result;
    result = null;
    call = null;
    if (r != null) r.error("local", s, null);
  }

  static byte[] read(InputStream is, int max) throws IOException {
    try (InputStream in = is;
        ByteArrayOutputStream out = new ByteArrayOutputStream()) {
      byte[] chunk = new byte[32768];
      int n;
      while ((n = in.read(chunk)) != -1) {
        if (n + out.size() > max) throw new IOException();
        out.write(chunk, 0, n);
      }
      return out.toByteArray();
    }
  }

  static SecretKey deviceKey() throws Exception {
    KeyStore store = KeyStore.getInstance("AndroidKeyStore");
    store.load(null);
    if (store.containsAlias("ledger")) return (SecretKey) store.getKey("ledger", null);
    KeyGenerator gen = KeyGenerator.getInstance("AES", "AndroidKeyStore");
    gen.init(
        new KeyGenParameterSpec.Builder(
                "ledger", KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes("GCM")
            .setEncryptionPaddings("NoPadding")
            .build());
    return gen.generateKey();
  }

  static byte[] crypt(byte[] input, boolean encrypt, String pw) throws Exception {
    byte[] salt = new byte[16];
    SecretKey key;
    if (encrypt) new SecureRandom().nextBytes(salt);
    else System.arraycopy(input, 0, salt, 0, 16);
    if (pw == null) key = deviceKey();
    else
      key =
          new SecretKeySpec(
              SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                  .generateSecret(new PBEKeySpec(pw.toCharArray(), salt, 600000, 256))
                  .getEncoded(),
              "AES");
    Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
    if (!encrypt) {
      cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(128, input, 16, 12));
      return cipher.doFinal(input, 28, input.length - 28);
    }
    cipher.init(Cipher.ENCRYPT_MODE, key);
    ByteArrayOutputStream out = new ByteArrayOutputStream();
    out.write(salt);
    out.write(cipher.getIV());
    out.write(cipher.doFinal(input));
    return out.toByteArray();
  }

  void process(MethodCall c, Uri uri) {
    worker.execute(
        () -> {
          try {
            Object v = true;
            AtomicFile file = new AtomicFile(new File(getFilesDir(), "book.gcm"));
            ContentResolver cr = getContentResolver();
            switch (c.method) {
              case "scanNote":
                v = ScanNote.read(cr, uri);
                break;
              case "noteText":
                {
                  byte[] raw = read(cr.openInputStream(uri), 1048576);
                  v =
                      StandardCharsets.UTF_8
                          .newDecoder()
                          .decode(java.nio.ByteBuffer.wrap(raw))
                          .toString();
                  break;
                }
              case "load":
                {
                  Map<String, Object> info = new HashMap<>();
                  info.put(
                      "book",
                      file.getBaseFile().exists()
                          ? new String(crypt(file.readFully(), false, null), StandardCharsets.UTF_8)
                          : EMPTY);
                  info.put("lock", prefs.getBoolean("lock", false));
                  info.put("notify", prefs.getBoolean("notify", false));
                  v = info;
                  break;
                }
              case "save":
                {
                  byte[] data =
                      crypt(
                          ((String) c.argument("book")).getBytes(StandardCharsets.UTF_8),
                          true,
                          null);
                  FileOutputStream out = file.startWrite();
                  try {
                    out.write(data);
                    file.finishWrite(out);
                  } catch (Exception e) {
                    file.failWrite(out);
                    throw e;
                  }
                  prefs
                      .edit()
                      .putString("total", c.argument("total"))
                      .putInt("count", (Integer) c.argument("count"))
                      .putString("next", c.argument("next"))
                      .apply();
                  try {
                    Summary.update(this);
                  } catch (RuntimeException ignored) {
                  }
                  break;
                }
              case "attach":
                {
                  Map<String, String> f = new HashMap<>();
                  String name = "附件";
                  try (Cursor cur =
                      cr.query(
                          uri, new String[] {OpenableColumns.DISPLAY_NAME}, null, null, null)) {
                    if (cur != null && cur.moveToFirst() && cur.getString(0) != null)
                      name = cur.getString(0);
                  }
                  f.put("name", name);
                  f.put("mime", cr.getType(uri));
                  f.put(
                      "data",
                      android.util.Base64.encodeToString(
                          read(cr.openInputStream(uri), 4194304), android.util.Base64.NO_WRAP));
                  v = f;
                  break;
                }
              case "backup":
                try (OutputStream out = cr.openOutputStream(uri, "wt")) {
                  out.write(
                      crypt(
                          ((String) c.argument("book")).getBytes(StandardCharsets.UTF_8),
                          true,
                          c.argument("password")));
                }
                break;
              case "restore":
                v =
                    new String(
                        crypt(
                            read(cr.openInputStream(uri), 24000100), false, c.argument("password")),
                        StandardCharsets.UTF_8);
                break;
              case "excel":
                try (OutputStream out = cr.openOutputStream(uri, "wt")) {
                  Export.excel(out, c.arguments());
                }
                break;
              case "share":
              case "view":
                {
                  Intent intent = Export.intent(this, c);
                  runOnUiThread(
                      () -> {
                        try {
                          startActivity(Intent.createChooser(intent, null));
                          finishResult(true);
                        } catch (Exception ex) {
                          fail("无法打开");
                        }
                      });
                  return;
                }
              default:
                throw new IOException();
            }
            final Object answer = v;
            runOnUiThread(() -> finishResult(answer));
          } catch (Exception e) {
            runOnUiThread(() -> fail(c.method.equals("restore") ? "密码错误或备份无效" : "操作失败，请检查文件或可用空间"));
          }
        });
  }
}
