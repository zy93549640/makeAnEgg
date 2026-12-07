param([Parameter(Mandatory=$true)][string]$CaptureDirectory,[switch]$Critical)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Drawing;
using System.Drawing.Imaging;
using System.Windows.Forms;

public static class SwordWindowProbe {
 [DllImport("gdi32.dll")] static extern IntPtr CreateRectRgn(int a,int b,int c,int d);
 [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
 [DllImport("gdi32.dll")] static extern bool PtInRegion(IntPtr h,int x,int y);
 [DllImport("user32.dll")] static extern int GetWindowRgn(IntPtr w,IntPtr r);
 [StructLayout(LayoutKind.Sequential)] struct Rect {public int left,top,right,bottom;}
 [DllImport("gdi32.dll")] static extern int GetRgnBox(IntPtr r,out Rect box);
 [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr w,out Rect box);
 [StructLayout(LayoutKind.Sequential)] struct Point {public int x,y;public Point(int a,int b){x=a;y=b;}}
 [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr w,out Rect box);
 [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr w,ref Point p);
 [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
 [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr w,IntPtr after,int x,int y,int cx,int cy,uint flags);
 [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr w,int command);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr CreateWindowEx(uint ex,string kind,string title,uint style,int x,int y,int width,int height,IntPtr parent,IntPtr menu,IntPtr instance,IntPtr data);
 [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr w);
 [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr w);
 [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
 public static long[] Inspect(long handle,string path) {
  IntPtr oldDpi=SetThreadDpiAwarenessContext(new IntPtr(-4));
  var region=CreateRectRgn(0,0,0,0);
  int kind=GetWindowRgn(new IntPtr(handle),region);
  if(kind==0) throw new Exception("No native window region");
  Rect box,client;GetRgnBox(region,out box);GetClientRect(new IntPtr(handle),out client);
  long visible=0,missing=0,blank=0,blocked=0;
  using(var bmp=new Bitmap(path)) {
   var data=bmp.LockBits(new Rectangle(0,0,bmp.Width,bmp.Height),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
   var pixels=new byte[data.Stride*data.Height];Marshal.Copy(data.Scan0,pixels,0,pixels.Length);
   for(int y=0;y<bmp.Height;y+=2)for(int x=0;x<bmp.Width;x+=2) {
    byte a=pixels[y*data.Stride+x*4+3];bool inside=PtInRegion(region,x*(client.right-client.left)/bmp.Width,y*(client.bottom-client.top)/bmp.Height);
    if(a>=128){visible++;if(!inside){missing++;if(missing<4)Console.WriteLine("CLIPPED "+x+","+y+" alpha="+a);}}
    // Far above the actors/effects is a guaranteed transparent click-through area.
    if(y<80&&a==0){blank++;if(inside)blocked++;}
   }
   bmp.UnlockBits(data);
  }
  long passThrough=0,solidTargetsGame=0;
  Rect window;GetWindowRect(new IntPtr(handle),out window);
  bool wasVisible=IsWindowVisible(new IntPtr(handle));
  // Use a native backdrop under the same per-monitor DPI context as the game;
  // WinForms can apply its cached scaling a second time on mixed-DPI desktops.
  var backdrop=CreateWindowEx(0x08000088,"BUTTON","Sword native hit-test backdrop",0x90000000,window.left,window.top,window.right-window.left,window.bottom-window.top,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero);
  if(backdrop==IntPtr.Zero)throw new Exception("Could not create native backdrop");
  try {
   SetWindowPos(backdrop,new IntPtr(-1),window.left,window.top,window.right-window.left,window.bottom-window.top,0x50);
   ShowWindow(new IntPtr(handle),4);
   SetWindowPos(new IntPtr(handle),new IntPtr(-1),0,0,0,0,0x53);
   System.Threading.Thread.Sleep(150);Application.DoEvents();
   var empty=new Point(client.right/2,20);ClientToScreen(new IntPtr(handle),ref empty);
   var solid=new Point(client.right/4,client.bottom*800/1280);ClientToScreen(new IntPtr(handle),ref solid);
   passThrough=WindowFromPoint(empty)==backdrop?1:0;
   solidTargetsGame=WindowFromPoint(solid)==new IntPtr(handle)?1:0;
   if(passThrough==0||solidTargetsGame==0) {
    Rect back;GetWindowRect(backdrop,out back);
    Console.WriteLine("HITTEST game="+handle+" backdrop="+backdrop+" backrect="+back.left+","+back.top+","+back.right+","+back.bottom+" empty="+empty.x+","+empty.y+"->"+WindowFromPoint(empty)+" solid="+solid.x+","+solid.y+"->"+WindowFromPoint(solid));
   }
  } finally {DestroyWindow(backdrop);if(!wasVisible)ShowWindow(new IntPtr(handle),0);}
  DeleteObject(region);SetThreadDpiAwarenessContext(oldDpi);return new long[]{kind,visible,missing,blank,blocked,box.left,box.top,box.right,box.bottom,client.right,client.bottom,passThrough,solidTargetsGame};
 }
}
'@ -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Runtime.InteropServices,System.Private.Windows.GdiPlus,System.Private.Windows.Core,System.Windows.Forms,System.Windows.Forms.Primitives,System.ComponentModel.Primitives,System.ComponentModel,System.Console,System.Threading.Thread
$rows=@()
$frames=if($Critical){@(100,146,210,238,252,272,292,300,328,370)}else{@(100,132,140,154,168,172,186,208)}
foreach($frame in $frames) {
 $ready=Join-Path $CaptureDirectory 'window.json'
 $deadline=(Get-Date).AddSeconds(50)
 do {
  $state=$null
  if(Test-Path -LiteralPath $ready){try{$state=Get-Content -LiteralPath $ready -Raw | ConvertFrom-Json}catch{}}
  if($state -and $state.frame -eq $frame){break}
  if((Get-Date) -gt $deadline){throw ('Window probe timed out at '+$frame)}
  Start-Sleep -Milliseconds 100
 }while($true)
 $values=[SwordWindowProbe]::Inspect([long]$state.handle,(Join-Path $CaptureDirectory ('native_{0:D4}.png' -f $frame)))
 $rows += [pscustomobject]@{frame=$frame;region_type=$values[0];opaque_samples=$values[1];clipped_samples=$values[2];blank_samples=$values[3];blocked_blank_samples=$values[4];bounds=$values[5..8];client_size=$values[9..10];blank_targets_backdrop=$values[11];solid_targets_game=$values[12]}
 New-Item -ItemType File -Path (Join-Path $CaptureDirectory ('ack_{0:D4}' -f $frame)) -Force | Out-Null
}
$rows | ConvertTo-Json | Set-Content (Join-Path $CaptureDirectory 'native_region_check.json') -Encoding utf8
$rows | ConvertTo-Json
if(@($rows | Where-Object {$_.clipped_samples -gt 0 -or $_.blocked_blank_samples -gt 0 -or $_.blank_targets_backdrop -ne 1 -or $_.solid_targets_game -ne 1}).Count){throw 'Native region or underlying-window hit test failed'}
