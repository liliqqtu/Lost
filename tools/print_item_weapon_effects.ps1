# 读取本地 FE8 ROM 中的道具与武器效果，打印 FEBuilder 返回的地址与名称。

Set-Location "E:\FFB"
[System.IO.Directory]::SetCurrentDirectory("E:\FFB")
$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$program = $asm.GetType('FEBuilderGBA.Program')
$romType = $asm.GetType('FEBuilderGBA.ROM')

$configType = $asm.GetType('FEBuilderGBA.Config')
$config = [System.Activator]::CreateInstance($configType)
$program.GetProperty('Config').SetValue($null, $config, $null)

$rom = [System.Activator]::CreateInstance($romType)
$ver = ""
$rom.Load("E:\FFB\ROM\fire-emblem-sacred-stones-cn.gba", [ref]$ver)
$program.GetProperty('ROM').SetValue($null, $rom, $null)

$formType = $asm.GetType('FEBuilderGBA.ItemWeaponEffectForm')
$list = $formType.GetMethod('MakeList', [System.Reflection.BindingFlags]'Static,Public,NonPublic').Invoke($null, @())

foreach ($item in $list) {
    Write-Output ("Addr: 0x{0:X8} Name: {1}" -f $item.addr, $item.name)
}
