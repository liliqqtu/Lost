Set-Location "E:\FFB"
[System.IO.Directory]::SetCurrentDirectory("E:\FFB")
$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$program = $asm.GetType('FEBuilderGBA.Program')
$program.GetMethod('LoadROM', [Type[]]@([string], [string])).Invoke($null, @("E:\FFB\ROM\fire-emblem-sacred-stones-cn.gba", ""))

$formType = $asm.GetType('FEBuilderGBA.ItemWeaponEffectForm')
$form = [System.Activator]::CreateInstance($formType)

# 获取它的所有控件
$fields = $formType.GetFields([System.Reflection.BindingFlags]'Instance,NonPublic,Public')
Write-Output "ItemWeaponEffectForm Loaded!"
$addrList = $formType.GetField('AddressList', [System.Reflection.BindingFlags]'Instance,NonPublic,Public').GetValue($form)
Write-Output "AddressList count: $($addrList.Items.Count)"
for ($i = 0; $i -lt [Math]::Min($addrList.Items.Count, 50); $i++) {
    Write-Output "[$i] $($addrList.Items[$i].ToString())"
}
