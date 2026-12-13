# 用本地 FEBuilder 加载 FE8 ROM，并读取道具效果指针表中的法术信息。

Set-Location "E:\FFB"
[System.IO.Directory]::SetCurrentDirectory("E:\FFB")
$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$program = $asm.GetType('FEBuilderGBA.Program')
$program.GetMethod('InitSystem').Invoke($null, @())
$program.GetMethod('LoadROM').Invoke($null, @("E:\FFB\ROM\fire-emblem-sacred-stones-cn.gba"))

Write-Output "ROM Loaded: $($program.GetProperty('ROM').GetValue($null, $null).RomInfo.VersionToFilename)"

$formType = $asm.GetType('FEBuilderGBA.ItemEffectPointerForm')
$form = [System.Activator]::CreateInstance($formType)
$addrListField = $formType.GetField('AddressList', [System.Reflection.BindingFlags]'Instance,NonPublic,Public')
$addrList = $addrListField.GetValue($form)
Write-Output "ItemEffectPointerForm Items Count: $($addrList.Items.Count)"
for ($i = 0; $i -lt [Math]::Min($addrList.Items.Count, 45); $i++) {
    $str = $addrList.Items[$i].ToString()
    Write-Output "Item ${i}: ${str}"
}
