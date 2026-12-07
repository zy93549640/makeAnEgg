param([Parameter(Mandatory=$true)][string]$CaptureDirectory,[Parameter(Mandatory=$true)][string]$OutputFile,[int]$First=60,[int]$Last=220)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Private.Windows.GdiPlus,System.Private.Windows.Core -TypeDefinition @'
using System;
using System.IO;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class InkPreviewGif {
  static byte[] Pixels(Bitmap image) {
    var locked=image.LockBits(new Rectangle(0,0,image.Width,image.Height),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
    var bytes=new byte[locked.Stride*image.Height]; Marshal.Copy(locked.Scan0,bytes,0,bytes.Length);image.UnlockBits(locked);return bytes;
  }
  static int Key(byte[] pixels,int p) {return (pixels[p+2]>>3)*1024+(pixels[p+1]>>3)*32+(pixels[p]>>3);}
  public static void Write(string directory, string target, int first, int last) {
    var counts=new long[32768];var red=new long[32768];var green=new long[32768];var blue=new long[32768];
    for(int i=first;i<last;i+=8) {
      using(var bitmap=new Bitmap(Path.Combine(directory,"frame_"+i.ToString("D4")+".png"))) {
        var pixels=Pixels(bitmap);
        for(int p=0;p<pixels.Length;p+=16) {int k=Key(pixels,p);counts[k]++;blue[k]+=pixels[p];green[k]+=pixels[p+1];red[k]+=pixels[p+2];}
      }
    }
    var keys=new int[32768];for(int i=0;i<keys.Length;i++)keys[i]=i;
    Array.Sort(keys,(a,b)=>counts[b].CompareTo(counts[a]));
    var colors=new Color[256];
    for(int i=0;i<256;i++){int k=keys[i];long c=Math.Max(1,counts[k]);colors[i]=Color.FromArgb((int)(red[k]/c),(int)(green[k]/c),(int)(blue[k]/c));}
    var lookup=new byte[32768];
    for(int k=0;k<lookup.Length;k++){
      int r=((k>>10)&31)*8+4,g=((k>>5)&31)*8+4,b=(k&31)*8+4,best=int.MaxValue;
      for(int j=0;j<256;j++){int dr=r-colors[j].R,dg=g-colors[j].G,db=b-colors[j].B;int error=dr*dr+dg*dg+db*db;if(error<best){best=error;lookup[k]=(byte)j;}}
    }
    using (var output = new BinaryWriter(File.Create(target))) {
      bool header = false;
      for (int i = first; i < last; i += 2) {
        byte[] data;
        using(var bitmap = new Bitmap(Path.Combine(directory, "frame_"+i.ToString("D4")+".png")))
        using(var memory = new MemoryStream())
        using(var indexed=new Bitmap(bitmap.Width,bitmap.Height,PixelFormat.Format8bppIndexed)) {
          var clipPalette=indexed.Palette;for(int j=0;j<256;j++)clipPalette.Entries[j]=colors[j];indexed.Palette=clipPalette;
          var pixels=Pixels(bitmap);var locked=indexed.LockBits(new Rectangle(0,0,indexed.Width,indexed.Height),ImageLockMode.WriteOnly,PixelFormat.Format8bppIndexed);
          var indices=new byte[locked.Stride*indexed.Height];
          for(int y=0;y<indexed.Height;y++)for(int x=0;x<indexed.Width;x++)indices[y*locked.Stride+x]=lookup[Key(pixels,(y*indexed.Width+x)*4)];
          Marshal.Copy(indices,0,locked.Scan0,indices.Length);indexed.UnlockBits(locked);
          indexed.Save(memory, ImageFormat.Gif); data=memory.ToArray();
        }
        int p=13;
        byte packed=data[10];
        byte[] global = null;
        if((packed&128)!=0) { int n=3*(1<<((packed&7)+1)); global=new byte[n]; Array.Copy(data,p,global,0,n);p+=n; }
        if(!header) {
          output.Write(System.Text.Encoding.ASCII.GetBytes("GIF89a"));
          output.Write(data,6,4); output.Write((byte)0x70);output.Write((byte)0);output.Write((byte)0);
          output.Write(new byte[]{0x21,0xff,11}); output.Write(System.Text.Encoding.ASCII.GetBytes("NETSCAPE2.0"));
          output.Write(new byte[]{3,1,0,0,0}); header=true;
        }
        while(data[p]==0x21) {p+=2; while(data[p]!=0) {p+=data[p]+1;} p++;}
        if(data[p]!=0x2c) throw new InvalidDataException("No GIF image");
        int image=p; byte imagePacked=data[p+9]; p+=10;
        byte[] palette=global; int tableSize=packed&7;
        if((imagePacked&128)!=0) {tableSize=imagePacked&7; int n=3*(1<<(tableSize+1));palette=new byte[n];Array.Copy(data,p,palette,0,n);p+=n;}
        int delay=2;
        output.Write(new byte[]{0x21,0xf9,4,4,(byte)delay,0,0,0});
        output.Write(data,image,9); output.Write((byte)(128|(imagePacked&64)|tableSize)); output.Write(palette);
        int start=p; p++; while(data[p]!=0) {p+=data[p]+1;} p++;
        output.Write(data,start,p-start);
      }
      output.Write((byte)0x3b);
    }
  }
}
'@
[InkPreviewGif]::Write($CaptureDirectory,$OutputFile,$First,$Last)
