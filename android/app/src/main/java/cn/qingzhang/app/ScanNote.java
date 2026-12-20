package cn.qingzhang.app;

import android.content.ContentResolver;
import android.graphics.*;
import android.net.Uri;
import com.google.android.gms.tasks.Tasks;
import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.*;
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions;
import java.io.IOException;
import java.util.*;

final class ScanNote {
  static String read(ContentResolver cr, Uri uri) throws Exception {
    Bitmap src =
        ImageDecoder.decodeBitmap(
            ImageDecoder.createSource(cr, uri),
            (decoder, info, source) -> {
              int w = info.getSize().getWidth(), h = info.getSize().getHeight();
              double scale =
                  Math.min(1.0, Math.min(1536.0 / w, Math.sqrt(10000000.0 / (w * (double) h))));
              decoder.setTargetSize(Math.max(1, (int) (w * scale)), Math.max(1, (int) (h * scale)));
              decoder.setAllocator(ImageDecoder.ALLOCATOR_SOFTWARE);
            });
    TextRecognizer client =
        TextRecognition.getClient(new ChineseTextRecognizerOptions.Builder().build());
    StringBuilder note = new StringBuilder();
    try {
      int w = src.getWidth(), h = src.getHeight();
      float scale = Math.min(2.5f, Math.max(1f, 1080f / w));
      int step = (int) (1250 / scale), margin = (int) (130 / scale);
      for (int y = 0; y < h; y += step) {
        int start = Math.max(y - margin, 0), end = Math.min(h, y + step + margin);
        Bitmap tile =
            Bitmap.createBitmap(
                Math.round(w * scale), Math.round((end - start) * scale), Bitmap.Config.ARGB_8888);
        try {
          Canvas canvas = new Canvas(tile);
          canvas.drawColor(Color.WHITE);
          canvas.drawBitmap(
              src,
              new Rect(0, start, w, end),
              new Rect(0, 0, tile.getWidth(), tile.getHeight()),
              new Paint(Paint.FILTER_BITMAP_FLAG));
          Text text = Tasks.await(client.process(InputImage.fromBitmap(tile, 0)));
          List<Text.Line> lines = new ArrayList<>();
          for (Text.TextBlock block : text.getTextBlocks())
            for (Text.Line line : block.getLines()) {
              Rect rect = line.getBoundingBox();
              if (rect == null) continue;
              float center = rect.centerY() / scale + start;
              if (center >= y && center < y + step) lines.add(line);
            }
          lines.sort(Comparator.comparingInt(l -> l.getBoundingBox().centerY()));
          for (int i = 0; i < lines.size(); ) {
            Rect base = lines.get(i).getBoundingBox();
            List<Text.Line> group = new ArrayList<>();
            group.add(lines.get(i++));
            while (i < lines.size()
                && lines.get(i).getBoundingBox().centerY() - base.centerY() < base.height() * .48f)
              group.add(lines.get(i++));
            group.sort(Comparator.comparingInt(l -> l.getBoundingBox().left));
            for (Text.Line line : group) note.append(line.getText().replaceAll("\\s+", ""));
            note.append('\n');
          }
        } finally {
          tile.recycle();
        }
      }
    } finally {
      src.recycle();
      client.close();
    }
    if (note.length() == 0) throw new IOException();
    return note.toString();
  }
}
