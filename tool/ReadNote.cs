using System;
using System.IO;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using Windows.Media.Ocr;
using Windows.Graphics.Imaging;
using Windows.Storage;
using Windows.Globalization;
class ReadNote {
    static T Wait<T>(Windows.Foundation.IAsyncOperation<T> operation) { while(operation.Status==Windows.Foundation.AsyncStatus.Started)System.Threading.Thread.Sleep(10); return operation.GetResults(); }
    class Row { public string Text; public double Center,Height; }
    static Regex Complete=new Regex(@"^[\p{P}\p{S}卜]*20\d{2}[年.,·、]\d{1,2}[月.,·、]\d{1,2}日?[\u3400-\u9FFF]+\d+(?:\.\d+)?元$");
    static Regex Suffix=new Regex(@"[\u3400-\u9FFF]+\d+(?:\.\d+)?元$");
    static List<Row> Scan(BitmapDecoder decoder,OcrEngine engine,double limit) {
                var scale=Math.Min(limit,Math.Min(1280.0*limit/3.0,OcrEngine.MaxImageDimension)/decoder.PixelWidth);
                uint width=(uint)(scale*decoder.PixelWidth),height=(uint)(scale*decoder.PixelHeight);
                if(width==0||height==0||height>60000)throw new InvalidDataException("长图尺寸超出范围，请分段截图。");
                var items=new List<Row>();
                for(int top=0;top<height;top+=1300){
                    int y=Math.Max(top-160,0),end=Math.Min((int)height,top+1460);
                    var tr=new BitmapTransform{ScaledWidth=width,ScaledHeight=height,
                      Bounds=new BitmapBounds{X=0,Y=(uint)y,Width=width,Height=(uint)(end-y)}};
                    using(var bitmap=Wait(decoder.GetSoftwareBitmapAsync(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Ignore,tr,ExifOrientationMode.RespectExifOrientation, ColorManagementMode.DoNotColorManage))){
                        var result=Wait(engine.RecognizeAsync(bitmap));
                        var words=new List<OcrWord>();
                        foreach(var line in result.Lines)foreach(var word in line.Words){
                            var r=word.BoundingRect;
                            var middle=y+r.Y+r.Height/2;
                            if(middle>=top&&middle<top+1300) words.Add(word);
                        }
                        while(words.Count>0){
                            var first=words.OrderBy(w=>w.BoundingRect.Y+w.BoundingRect.Height/2).First().BoundingRect;
                            var row=words.Where(w=>w.BoundingRect.Y+w.BoundingRect.Height/2 < first.Y+first.Height*1.1).OrderBy(w=>w.BoundingRect.X).ToList();
                            if(row.Count==0)throw new InvalidDataException();
                            var str=String.Concat(row.Select(w=>w.Text)).Normalize(NormalizationForm.FormKC);
                            items.Add(new Row{Text=str,Center=(y+first.Y+first.Height/2)/scale,Height=first.Height/scale});
                            foreach(var w in row)words.Remove(w);
                        }
                    }
                }

                return items;
    }
    static int Main(string[] args) {
        try {
            if(args.Length<1)throw new ArgumentException("ReadNote.exe screenshot.png [draft.txt]");
            var engine=OcrEngine.TryCreateFromLanguage(new Language("zh-CN"));
            if(engine==null)throw new InvalidOperationException("请安装 Windows 简体中文 OCR 语言功能。");
            string input=Path.GetFullPath(args[0]);
            string output=args.Length>1?args[1]:input+".txt";
            var file=Wait(StorageFile.GetFileFromPathAsync(input));
            using(var stream=Wait(file.OpenReadAsync())){
                var decoder=Wait(BitmapDecoder.CreateAsync(stream));
                var main=Scan(decoder,engine,3.0);
                var alt=Scan(decoder,engine,2.8);
                var text=new StringBuilder();
                foreach(var line in main){
                    var str=line.Text;
                    if(!Complete.IsMatch(str)){
                        var match=Suffix.Match(str);
                        if(match.Success){
                            var other=alt.Where(r=>Math.Abs(r.Center-line.Center)<line.Height*.55 && Complete.IsMatch(r.Text) && r.Text.EndsWith(match.Value)).ToList();
                            if(other.Count==1)str=other[0].Text;
                        }
                    }
                    text.AppendLine(str);
                }
                if(text.Length==0) throw new InvalidDataException("未识别到文字。");
                using(var w=new StreamWriter(new FileStream(output,FileMode.CreateNew),new UTF8Encoding(true)))w.Write(text.ToString());
            }
            Console.WriteLine("草稿已生成，请核对姓名、日期和金额。");return 0;
        }catch(Exception e){Console.Error.WriteLine(e.Message);return 1;}
    }
}


