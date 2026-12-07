param([Parameter(Mandatory=$true)][string]$Reference,[Parameter(Mandatory=$true)][string]$Current)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public class CaptureDifference {
 public static double[] Measure(string a,string b) {
  using(var x=new Bitmap(a)) using(var y=new Bitmap(b)) {
   if(x.Size!=y.Size) throw new Exception("Capture dimensions differ");
   var rect=new Rectangle(0,0,x.Width,x.Height);
   var p=x.LockBits(rect,ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
   var q=y.LockBits(rect,ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
   var aa=new byte[p.Stride*p.Height];var bb=new byte[q.Stride*q.Height];
   Marshal.Copy(p.Scan0,aa,0,aa.Length);Marshal.Copy(q.Scan0,bb,0,bb.Length);
   long sum=0,count=0;int peak=0;
   for(int i=0;i<aa.Length;i+=4){int d=0;for(int c=0;c<3;c++)d+=Math.Abs(aa[i+c]-bb[i+c]);sum+=d;if(d>12)count++;peak=Math.Max(peak,d);}
   x.UnlockBits(p);y.UnlockBits(q);
   return new double[]{sum/(3.0*x.Width*x.Height),count/(double)(x.Width*x.Height),peak/3.0};
  }
 }
}
'@ -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Runtime.InteropServices,System.Private.Windows.GdiPlus,System.Private.Windows.Core
$rows=@()
foreach($file in Get-ChildItem -LiteralPath $Current -Filter 'frame_*.png') {
 $old=Join-Path $Reference $file.Name
 if(-not (Test-Path -LiteralPath $old)){continue}
 $metrics=[CaptureDifference]::Measure($old,$file.FullName)
 $rows += [pscustomobject]@{frame=$file.BaseName;mean_rgb_error_255=$metrics[0];pixels_over_4_rgb_fraction=$metrics[1];max_pixel_rgb_error=$metrics[2]}
}
$rows | ConvertTo-Json | Set-Content (Join-Path $Current 'pixel_comparison.json') -Encoding utf8
[pscustomobject]@{frames=$rows.Count;mean_rgb_error_255=($rows | Measure-Object mean_rgb_error_255 -Average).Average;worst_frame=($rows | Sort-Object mean_rgb_error_255 -Descending | Select-Object -First 1);exact_frames=@($rows | Where-Object {$_.max_pixel_rgb_error -eq 0}).Count} | ConvertTo-Json -Depth 4
