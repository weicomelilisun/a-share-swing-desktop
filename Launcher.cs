using System;
using System.Diagnostics;
using System.Threading;
using System.Windows.Forms;
using System.IO;
class Launcher {
 [STAThread] static void Main(){
  try {
   EventWaitHandle ev;
   if(EventWaitHandle.TryOpenExisting(@"Local\SwingShow202612",out ev)){
    using(ev){ev.Set();}return;
   }
   string dir=AppDomain.CurrentDomain.BaseDirectory;
   var start=new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,@"WindowsPowerShell\v1.0\powershell.exe"),
    "-NoProfile -ExecutionPolicy RemoteSigned -STA -File \""+Path.Combine(dir,"main.ps1")+"\"");
   start.WorkingDirectory=dir; start.UseShellExecute=false; start.CreateNoWindow=true;
   using(var app=Process.Start(start)){
    if(app.WaitForExit(4000)&&app.ExitCode!=0) MessageBox.Show("启动失败，请检查程序文件。","波段观察");
   }
  }catch(Exception e){MessageBox.Show(e.Message,"波段观察");}
 }
}
