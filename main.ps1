param([switch]$Test,[switch]$CheckPush,[switch]$Tray,[switch]$Resend)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
[Net.ServicePointManager]::SecurityProtocol='Tls12'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
function Get-Signal($code){
 $d=(Invoke-RestMethod "https://web.ifzq.gtimg.cn/appstock/app/fqkline/get?param=$code,day,,,40,qfq" -TimeoutSec 6).data.$code
 $k=$d.qfqday
 if(!$k){$k=$d.day}
 if($k.Count -lt 21){throw '日线不足'}
 $c=@($k|ForEach-Object {[decimal]$_[2]})
 $m5=($c[-5..-1]|Measure-Object -Average).Average
 $m20=($c[-20..-1]|Measure-Object -Average).Average
 $v=($k[-6..-2]|ForEach-Object {[double]$_[5]}|Measure-Object -Average).Average
 $ratio=if($v){[math]::Round([double]$k[-1][5]/$v,2)}else{0}
 $signal=if($c[-1] -gt $m5 -and $m5 -gt $m20 -and $ratio -ge 1.2){'放量走强'}elseif($c[-1] -lt $m20){'低于20日线'}else{'观察'}
 @($code,$k[-1][0],$c[-1],[math]::Round($m5,2),[math]::Round($m20,2),$ratio,$signal)
}
$book=[pscustomobject]@{cash=50000;orders=@()}
if(Test-Path ledger.json){$book=Get-Content ledger.json -Raw|ConvertFrom-Json}
function Get-Position($code){
 [int](($book.orders|Where-Object code -eq $code|Measure-Object qty -Sum).Sum)
}
function New-Order($code,$day,[decimal]$price,[int]$qty){
 if($price -le 0 -or $book.cash -lt $price*$qty){throw '余额不足或价格无效'}
 $past=@($book.orders|Where-Object code -eq $code)
 if($past.Count -and $past[-1].day -ge $day){throw '每只股票每个行情日限操作一次，不能倒序成交'}
 if((Get-Position $code)+$qty -lt 0){throw '持仓不足'}
 [pscustomobject]@{cash=[decimal]$book.cash - ($qty * $price);orders=@($book.orders)+@([pscustomobject]@{code=$code;day=$day;price=$price;qty=$qty})}
}
$f=New-Object Windows.Forms.Form
$f.Text='AI 股票助手  ·  本地模拟版'
$f.ClientSize='900,620'
$f.StartPosition='CenterScreen'
$f.BackColor='#F1F5F9'
$f.Font=New-Object Drawing.Font('Microsoft YaHei UI',10)
function Add-Control($type,$label,$x,$y,$w,$h=34){
 $a=New-Object "Windows.Forms.$type"
 $a.SetBounds($x,$y,$w,$h)
 $a.Text=$label
 if($type -eq 'Button'){$a.BackColor='#116B65';$a.ForeColor='White';$a.FlatStyle='Flat'}
 $f.Controls.Add($a)
 $a
}
$title=Add-Control Label '波段观察   /   模拟账户' 24 16 440 40
$title.Font=New-Object Drawing.Font('Microsoft YaHei UI',16)
$balance=Add-Control Label '' 490 24 400
$watch=Add-Control TextBox 'sh600000,sz000001,sh600519' 24 70 525
if(Test-Path watch.txt){$watch.Text=Get-Content watch.txt -First 1}
$scan=Add-Control Button '扫描自选股' 560 66 135
$auto=Add-Control CheckBox '每 30 分钟扫描' 715 65 180
$grid=Add-Control ListView '' 24 115 852 225
$grid.View='Details';$grid.FullRowSelect=$true;$grid.MultiSelect=$false;$grid.HideSelection=$false
foreach($s in '代码','日线日期','价格','5日均线','20日均线','量比¹','信号','持股'){[void]$grid.Columns.Add($s,103)}
$note=Add-Control Label '¹ 当日量 ÷ 前5日均量。价格 > 5日线 > 20日线且量比 ≥ 1.2 时标记放量走强。盘中日线未收盘。' 24 350 860
$buy=Add-Control Button '模拟买入 100 股' 24 390 165
$sell=Add-Control Button '模拟卖出 100 股' 200 390 165
$history=Add-Control Button '成交记录' 376 390 120
$info=Add-Control Label '按所示日线价记账，不计费用和滑点。' 510 396 380
$key=Add-Control TextBox '' 24 450 332
$key.UseSystemPasswordChar=$true
$site=Add-Control Button '飞书机器人设置指南' 365 446 180
$push=Add-Control Button '测试飞书' 555 446 120
$notify=Add-Control CheckBox '推送新信号' 700 446 175
$hint=Add-Control Label '粘贴飞书群机器人 Webhook，仅本次有效。安全关键词填「波段观察」。模拟交易仅在电脑确认。' 24 492 860
$status=Add-Control Label '输入最多 12 个代码，用英文逗号分隔。示例仅用于测试。关闭窗口即停止扫描。' 24 545 850 70
function Update-Account{
 $balance.Text="模拟现金  ¥ $($book.cash)    |    累计成交 $($book.orders.Count) 笔"
 foreach($row in $grid.Items){$row.SubItems[7].Text=[string](Get-Position $row.Text)}
}
function Send-Notice($msg){
 $url=$key.Text.Trim()
 if($url -cnotmatch '^https://open\.feishu\.cn/open-apis/bot/v2/hook/[a-zA-Z0-9_-]+$'){throw '地址格式错误'}
 $body=@{msg_type='text';content=@{text="波段观察 · 模拟`n$msg"}}|ConvertTo-Json -Depth 4
 $result=Invoke-RestMethod -Uri $url -MaximumRedirection 0 -Method Post -ContentType 'application/json;charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 8
 if($null -eq $result.code -or $result.code -ne 0){throw "Feishu code=$($result.code)"}
}
$seen=@{}
function Invoke-Scan{
 $codes=@($watch.Text.ToLower() -split '[,， ]+'|Where-Object {$_}|Select-Object -Unique)
 if(!$codes.Count -or $codes.Count -gt 12 -or ($codes -notmatch '^(sh6|sz[03])[0-9]{5}$')){$status.Text='请检查代码格式，如 sh600000,sz000001';return}
 if(!$Test){$watch.Text|Set-Content watch.txt}
 $grid.Items.Clear();$bad=@();$news=@()
 foreach($code in $codes){
 $status.Text="正在获取 $code";$status.Refresh()
 try{
 $r=Get-Signal $code
 $item=$grid.Items.Add($code)
 foreach($val in $r[1..6]){[void]$item.SubItems.Add([string]$val)}
 [void]$item.SubItems.Add('0')
 if($r[6] -ne '观察' -and $r[1] -eq (Get-Date -Format yyyy-MM-dd)){
 $line="$code $($r[1]) $($r[6])"
 if(!$seen[$line]){$news+=$line}
 }
 }catch{$bad+=$code}
 }
 Update-Account
 $status.Text="$(Get-Date -Format HH:mm) 腾讯前复权日线，可能延迟。成功 $($grid.Items.Count) 只。失败 $bad"
 if($notify.Checked -and $news.Count){
 try{Send-Notice ($news -join [Environment]::NewLine);foreach($line in $news){$seen[$line]=1};$status.Text+=' 推送已提交'}catch{$status.Text+=' 推送失败，请测试飞书。'}
 }
}
function Submit-Trade([int]$qty){
 if(!$grid.SelectedItems.Count){$status.Text='请先点击一行行情';return}
 $i=$grid.SelectedItems[0];$code=$i.Text;$day=$i.SubItems[1].Text;$price=[decimal]$i.SubItems[2].Text
 try{
 if($day -ne (Get-Date -Format yyyy-MM-dd)){throw '仅允许使用当日行情模拟成交'}
 $next=New-Order $code $day $price $qty
 if([Windows.Forms.MessageBox]::Show("模拟账户 $code  变动 $qty 股，每股 $price 元。确认记账？",'模拟成交','YesNo','Question','Button2') -eq 'Yes'){
 $next|ConvertTo-Json -Depth 5|Set-Content ledger.tmp -Encoding UTF8
 Move-Item ledger.tmp ledger.json -Force
 $script:book=$next
 Update-Account
 $status.Text='模拟成交已保存'
 }
 }catch{$status.Text=$_.Exception.Message}
}
$buy.Add_Click({Submit-Trade 100})
$sell.Add_Click({Submit-Trade -100})
$history.Add_Click({[void][Windows.Forms.MessageBox]::Show("日期 / 代码 / 股数（负数为卖出） / 价格`n"+(($book.orders|Select-Object -Last 20|ForEach-Object {"$($_.day)   $($_.code)   $($_.qty)   $($_.price)"}) -join "`n"),'最近20笔模拟成交')})
$site.Add_Click({Start-Process 'https://open.feishu.cn/document/client-docs/bot-v3/add-custom-bot'})
$push.Add_Click({try{Send-Notice '测试消息：本机模拟助手已连接';$status.Text='请求已受理，请在飞书核对是否收到'}catch{$status.Text='推送失败，请检查网络、Webhook 和安全关键词'}})
$scan.Add_Click({Invoke-Scan})
$timer=New-Object Windows.Forms.Timer
$timer.Interval=1800000
$timer.Add_Tick({Invoke-Scan})
$auto.Add_CheckedChanged({$timer.Enabled=$auto.Checked;if($auto.Checked){Invoke-Scan}})
Update-Account
. "$PSScriptRoot\version2.ps1"
if($Resend){
 try{
 $day=Get-Date -Format yyyy-MM-dd
 if((Test-Path sent.txt) -and (Get-Content sent.txt -First 1) -eq $day){'already sent';exit}
 $r=Read-Report
 if(!$daily.Checked -or $r.date -ne $day -or !$r.items.Count -or !$r.time.StartsWith("$day 15:")){throw 'not ready'}
 Send-Notice (Format-Report $r)
 $day|Set-Content sent.txt
 "Feishu code=0 count=$($r.items.Count)"
 }catch{if($_.Exception.Message -match '^(Feishu code=\d*|not ready|地址格式错误)$'){$_.Exception.Message}else{$_.Exception.GetType().Name; $_.InvocationInfo.ScriptLineNumber};exit 1}
 exit
}
if($CheckPush){. "$PSScriptRoot\check.ps1";exit}
if($Test){
 Invoke-Scan
 $status.Text
 if(!$grid.Items.Count){throw '行情不可用'}
 $book=[pscustomobject]@{cash=50000;orders=@()}
 $book=New-Order sh600000 '2026-10-12' 10 100
 if((Get-Position sh600000) -ne 100){throw 'position'}
 $book=New-Order sh600000 '2026-10-13' 11 -100
 if($book.cash -ne 50100){throw 'cash'}
 'OK'
 exit
}
$mutex=New-Object Threading.Mutex($false,'Local\SwingSim202612')
if($mutex.WaitOne(0)){
 $showSignal=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,'Local\SwingShow202612')
 $restoreTimer=New-Object Windows.Forms.Timer
 $restoreTimer.Interval=250
 $restoreTimer.Add_Tick({
  if($showSignal.WaitOne(0)){
   $f.Show();$f.WindowState='Normal';$f.BringToFront();$f.Activate()
  }
 })
 $restoreTimer.Start()
 try{[Windows.Forms.Application]::Run($f)}finally{$restoreTimer.Dispose();$showSignal.Dispose();$mutex.ReleaseMutex()}
}else{
 try{$signal=[Threading.EventWaitHandle]::OpenExisting('Local\SwingShow202612');[void]$signal.Set();$signal.Dispose()}catch{[void][Windows.Forms.MessageBox]::Show('助手已运行，请双击托盘图标。')}
}







