$f.Text='波段观察 2.0  |  本地模拟账户'
$f.ClientSize='900,695'
$title.Text='波段观察   /   2.0 模拟版'
$status.SetBounds(24,630,850,60)
$hint.Text='输入飞书机器人 Webhook，关键词「波段观察」。保存后仅当前 Windows 用户可解密。'
$market=Add-Control Button '扫描沪深 A 股' 24 525 168
$report=Add-Control Button '查看最近报告' 202 525 155
$save=Add-Control Button '加密保存地址' 367 525 155
$daily=Add-Control CheckBox '15:15 飞书日报' 540 525 170
$startup=Add-Control CheckBox '登录自启' 720 525 155
$desc=Add-Control Label '沪深初筛 → 成交额前60名复核日线 → 最多5只。最小化至托盘，双击恢复。关闭窗口退出。' 24 580 860
function Format-Report($r){
 $lines=@("沪深波段观察  |  $($r.time)  模拟","覆盖 $($r.count) 只，初筛 $($r.pool) 只，复核 $($r.checked) 只","规则：价格 > 5日线 > 20日线，成交量为前5日均量的1.2至3倍。")
 foreach($o in $r.items){
 $lines+="$($o.name) $($o.code)  $($o.price)元  量 $($o.ratio)倍  高于20日线 $($o.gap)%"
 }
 if(!$r.items.Count){$lines+='没有符合条件的股票'}
 $lines+='风险：放量后可能回落，偏离均线越远回撤空间越大。未核查公司公告。盘中数据未收盘，仅供模拟观察。'
 $lines -join [Environment]::NewLine
}
function Read-Report{Get-Content market.json -Encoding UTF8 -Raw|ConvertFrom-Json}
$report.Add_Click({try{[void][Windows.Forms.MessageBox]::Show((Format-Report (Read-Report)),'最近成功扫描 · 请核对日期')}catch{$status.Text='请先完成扫描'}})
$save.Add_Click({
 try{
 if($key.Text.Trim() -cnotmatch '^https://open\.feishu\.cn/open-apis/bot/v2/hook/[a-zA-Z0-9_-]+$'){throw 'format'}
 ConvertTo-SecureString $key.Text.Trim() -AsPlainText -Force|ConvertFrom-SecureString|Set-Content bot.dpapi -ErrorAction Stop
 $status.Text='已加密保存。日报需单独勾选。'
 }catch{$status.Text='保存失败，请检查飞书地址和目录权限'}
})
if((Test-Path bot.dpapi) -and !$Test -and !$CheckPush){
 try{$secret=Get-Content bot.dpapi -Raw; $key.Text=[Net.NetworkCredential]::new('',(ConvertTo-SecureString $secret.Trim())).Password}catch{$status.Text='无法解密，请重新填写地址'}
}
$daily.Checked=(Test-Path daily.on) -and !!$key.Text
$daily.Add_Click({
 if($daily.Checked){
 if(!(Test-Path bot.dpapi) -or !$key.Text){$daily.Checked=$false;$status.Text='请先加密保存飞书地址';return}
 'on'|Set-Content daily.on
 $status.Text='工作日 15:15 至 18:00 运行时补发当日日报，有当日候选才发。'
 }else{if(Test-Path daily.on){Remove-Item -LiteralPath daily.on}}
})
$link=Join-Path ([Environment]::GetFolderPath('Startup')) 'SwingSimV2.lnk'
$startup.Checked=Test-Path $link
$startup.Add_Click({
 try{
 if($startup.Checked){
 $sc=(New-Object -ComObject WScript.Shell).CreateShortcut($link)
 $sc.TargetPath="$PSHOME\powershell.exe"
 $sc.Arguments='-WindowStyle Minimized -NoProfile -ExecutionPolicy RemoteSigned -STA -File "'+$PSScriptRoot+'\main.ps1" -Tray'
 $sc.WorkingDirectory=$PSScriptRoot
 $sc.Save()
 }else{Remove-Item -LiteralPath $link}
 }catch{$startup.Checked=Test-Path $link;$status.Text='无法更改启动项'}
})
$icon=New-Object Windows.Forms.NotifyIcon
$icon.Icon=[Drawing.SystemIcons]::Application
$icon.Text='波段观察 2.0 · 双击恢复'
$icon.Add_DoubleClick({$f.Show();$f.WindowState='Normal';$f.Activate()})
$f.Add_Resize({if($f.WindowState -eq 'Minimized'){$icon.Visible=$true;$f.Hide()}})
$f.Add_FormClosed({$icon.Dispose()})
$f.Add_Shown({if($Tray){$f.WindowState='Minimized'}})
function Start-Market([bool]$scheduled){
 if($script:worker){return}
 try{
 $exe=(Get-Command python.exe -ErrorAction Stop).Source
 $script:worker=Start-Process -FilePath $exe -WorkingDirectory $PSScriptRoot -ArgumentList 'market.py' -WindowStyle Hidden -PassThru -RedirectStandardError "$PSScriptRoot\scan.log"
 $null=$script:worker.Handle
 $script:scheduledRun=$scheduled
 $market.Enabled=$false
 $status.Text='正在扫描沪深市场，完成后可查看报告。'
 }catch{$status.Text='无法启动扫描，请检查 Python 环境'}
}
$market.Add_Click({Start-Market $false})
$poll=New-Object Windows.Forms.Timer
$poll.Interval=2000
$poll.Add_Tick({
 $now=Get-Date
 $day=$now.ToString('yyyy-MM-dd')
 if($script:worker){
 if(!$script:worker.HasExited){return}
 $exitCode=$script:worker.ExitCode
 $script:worker.Dispose()
 $script:worker=$null
 "$(Get-Date -Format s) scheduled=$script:scheduledRun exit=[$exitCode]"|Add-Content delivery.log
 $market.Enabled=$true
 if($exitCode -ne 0){$status.Text='行情不完整或网络异常，未生成新报告。详情见 scan.log';return}
 try{
 $r=Read-Report
 $status.Text="已扫描 $($r.count) 只，符合条件 $($r.items.Count) 只。点击「查看最近报告」。"
 if($script:scheduledRun -and $daily.Checked -and $r.date -eq $day -and $r.items.Count -and $r.time.StartsWith($day)){
 Send-Notice (Format-Report $r)
 $day|Set-Content sent.txt
 "$(Get-Date -Format s) Feishu accepted"|Add-Content delivery.log
 $status.Text+=' 飞书已受理。'
 }
 }catch{$status.Text='读取报告或发送日报失败，请核对飞书设置。'}
 return
 }
 if($daily.Checked -and [int]$now.DayOfWeek -in 1..5 -and $now.ToString('HHmm') -ge '1515' -and $now.Hour -lt 18 -and $now -gt $script:retryAt){
 $script:retryAt=$now.AddMinutes(30)
 if(!(Test-Path sent.txt) -or (Get-Content sent.txt -First 1) -ne $day){Start-Market $true}
 }
})
$script:retryAt=[datetime]::MinValue
if(!$Test -and !$CheckPush){$poll.Start()}


$chartIcon=[Drawing.Icon]::ExtractAssociatedIcon("$env:windir\System32\perfmon.exe")
$f.Icon=$chartIcon
$icon.Icon=$chartIcon
$icon.Visible=$true
$trayMenu=New-Object Windows.Forms.ContextMenuStrip
$openItem=$trayMenu.Items.Add('打开波段观察')
$openItem.Add_Click({$f.Show();$f.WindowState='Normal';$f.Activate()})
$quitItem=$trayMenu.Items.Add('退出并停止日报')
$quitItem.Add_Click({$script:quitNow=$true;$f.Close()})
$icon.ContextMenuStrip=$trayMenu
$f.Add_FormClosing({param($sender,$eventArgs)
 if(!$script:quitNow -and $eventArgs.CloseReason -eq 'UserClosing'){$eventArgs.Cancel=$true;$f.Hide()}
})
$desc.Text='沪深初筛 → 成交额前60名复核 → 最多5只。关闭窗口后继续运行，右键托盘图标可退出。'

