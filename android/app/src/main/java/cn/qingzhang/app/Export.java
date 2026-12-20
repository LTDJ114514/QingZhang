package cn.qingzhang.app;

import android.content.*;
import android.graphics.*;
import android.net.Uri;
import androidx.core.content.FileProvider;
import io.flutter.plugin.common.MethodCall;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.zip.*;

final class Export {
  static Uri uri(Context ctx, File f) {
    return FileProvider.getUriForFile(ctx, "cn.qingzhang.app.files", f);
  }

  static Intent intent(Context ctx, MethodCall c) throws Exception {
    File folder = new File(ctx.getCacheDir(), "shared");
    folder.mkdirs();
    File[] old = folder.listFiles();
    if (old != null)
      for (File f : old) if (f.lastModified() < System.currentTimeMillis() - 86400000) f.delete();
    if (c.method.equals("view")) {
      File file = File.createTempFile("attachment", ".bin", folder);
      try (FileOutputStream out = new FileOutputStream(file)) {
        out.write(android.util.Base64.decode((String) c.argument("data"), 0));
      }
      String mime = c.argument("mime");
      return new Intent(Intent.ACTION_VIEW)
          .setDataAndType(uri(ctx, file), mime == null ? "*/*" : mime)
          .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
    }
    List<List<String>> lines = c.argument("lines");
    ArrayList<Uri> pages = new ArrayList<>();
    for (int start = 0; start < Math.max(lines.size(), 1); start += 42) {
      int end = Math.min(start + 42, lines.size());
      Bitmap image = Bitmap.createBitmap(1080, 420 + (end - start) * 72, Bitmap.Config.ARGB_8888);
      Canvas canvas = new Canvas(image);
      canvas.drawColor(0xfff3faf6);
      Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
      p.setColor(0xff00382c);
      p.setTextSize(46);
      p.setFakeBoldText(true);
      String name = c.argument("name");
      int len = p.breakText(name, true, 690, null);
      canvas.drawText(
          name.substring(0, len) + (len < name.length() ? "…" : "") + " · 对账单", 56, 88, p);
      p.setTextSize(32);
      p.setFakeBoldText(false);
      canvas.drawText(
          "截至 "
              + c.argument("date")
              + "    "
              + (start / 42 + 1)
              + " / "
              + Math.max(1, (lines.size() + 41) / 42),
          56,
          152,
          p);
      canvas.drawText("待收回  ¥" + c.argument("total"), 56, 225, p);
      for (int r = start - 1; r < end; r++) {
        int y = 320 + (r - start + 1) * 72;
        List<String> row = r < start ? Arrays.asList("日期", "类型", "变动", "余额") : lines.get(r);
        p.setColor(r < start ? 0xff006956 : 0xff17241f);
        for (int j = 0; j < 4; j++) {
          p.setTextAlign(j < 2 ? Paint.Align.LEFT : Paint.Align.RIGHT);
          String text = row.get(j);
          p.setTextSize(32);
          if (p.measureText(text) > 286) p.setTextSize(32 * 286 / p.measureText(text));
          canvas.drawText(text, new int[] {56, 304, 709, 1020}[j], y, p);
        }
      }
      File f = File.createTempFile("statement", ".png", folder);
      try (FileOutputStream out = new FileOutputStream(f)) {
        image.compress(Bitmap.CompressFormat.PNG, 100, out);
      }
      image.recycle();
      pages.add(uri(ctx, f));
    }
    Intent i =
        new Intent(pages.size() == 1 ? Intent.ACTION_SEND : Intent.ACTION_SEND_MULTIPLE)
            .setType("image/png")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
    if (pages.size() == 1) i.putExtra(Intent.EXTRA_STREAM, pages.get(0));
    else i.putParcelableArrayListExtra(Intent.EXTRA_STREAM, pages);
    return i;
  }

  static void part(ZipOutputStream out, String path, String xml) throws IOException {
    out.putNextEntry(new ZipEntry(path));
    out.write(xml.getBytes(StandardCharsets.UTF_8));
    out.closeEntry();
  }

  static void excel(OutputStream stream, List<List<String>> rows) throws IOException {
    String ns = "http://schemas.openxmlformats.org/";
    String rel = ns + "officeDocument/2006/relationships";
    String start =
        "<Relationships xmlns='"
            + ns
            + "package/2006/relationships'><Relationship Id='rId1' Type='"
            + rel;
    try (ZipOutputStream out = new ZipOutputStream(stream)) {
      part(
          out,
          "[Content_Types].xml",
          "<Types xmlns='"
              + ns
              + "package/2006/content-types'><Default Extension='rels'"
              + " ContentType='application/vnd.openxmlformats-package.relationships+xml'/><Default"
              + " Extension='xml' ContentType='application/xml'/><Override"
              + " PartName='/xl/workbook.xml'"
              + " ContentType='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml'/><Override"
              + " PartName='/xl/worksheets/sheet1.xml'"
              + " ContentType='application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml'/></Types>");
      part(
          out,
          "_rels/.rels",
          start + "/officeDocument' Target='xl/workbook.xml'/></Relationships>");
      part(
          out,
          "xl/_rels/workbook.xml.rels",
          start + "/worksheet' Target='worksheets/sheet1.xml'/></Relationships>");
      String sheet = ns + "spreadsheetml/2006/main";
      part(
          out,
          "xl/workbook.xml",
          "<workbook xmlns='"
              + sheet
              + "' xmlns:r='"
              + rel
              + "'><sheets><sheet name='流水' sheetId='1' r:id='rId1'/></sheets></workbook>");
      StringBuilder xml =
          new StringBuilder(
              "<worksheet xmlns='"
                  + sheet
                  + "'><cols><col min='1' max='7' width='18' customWidth='1'/><col min='8' max='9'"
                  + " width='44' customWidth='1'/></cols><sheetData>");
      int n = 0;
      for (List<String> row : rows) {
        xml.append("<row>");
        for (int j = 0; j < row.size(); j++) {
          String s = row.get(j);
          if (n > 0 && (j == 3 || j == 4)) xml.append("<c><v>").append(s).append("</v></c>");
          else
            xml.append("<c t='inlineStr'><is><t>")
                .append(
                    s.replaceAll("[\\x00-\\x08\\x0B\\x0C\\x0E-\\x1F]", "")
                        .replace("&", "&amp;")
                        .replace("<", "&lt;")
                        .replace(">", "&gt;"))
                .append("</t></is></c>");
        }
        xml.append("</row>");
        n++;
      }
      part(out, "xl/worksheets/sheet1.xml", xml.append("</sheetData></worksheet>").toString());
    }
  }
}
