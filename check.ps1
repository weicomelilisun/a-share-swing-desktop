function Invoke-RestMethod($Uri,$MaximumRedirection,$Method,$ContentType,$Body,$TimeoutSec){
 $data=[Text.Encoding]::UTF8.GetString($Body)|ConvertFrom-Json
 if($data.content.text -notlike '波段观察*测试' -or $data.msg_type -ne 'text'){throw 'payload'}
 @{code=$script:rc}
}
$key.Text='https://open.feishu.cn/open-apis/bot/v2/hook/demo'
$rc=0
Send-Notice '测试'
$rc=1
try{Send-Notice '测试';throw 'fail'}catch{if($_.Exception.Message -ne 'Feishu code=1'){throw}}
$key.Text='https://example.com/'
try{Send-Notice '测试';throw 'fail'}catch{if($_.Exception.Message -ne '地址格式错误'){throw}}
'OK'


$r=[pscustomobject]@{time="demo";count=1;pool=1;checked=1;items=@()}
if((Format-Report $r) -notmatch '波段观察'){throw 'report'}
$value=ConvertTo-SecureString 'demo-secret' -AsPlainText -Force|ConvertFrom-SecureString
if([Net.NetworkCredential]::new('',(ConvertTo-SecureString $value)).Password -ne 'demo-secret'){throw 'decrypt'}
'报告与加密往返测试通过'


