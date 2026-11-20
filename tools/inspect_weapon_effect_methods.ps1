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

# 看看 ItemWeaponEffectForm 里面的字段和静态方法
$formType = $asm.GetType('FEBuilderGBA.ItemWeaponEffectForm')
$formType.GetMethods([System.Reflection.BindingFlags]'Static,Public,NonPublic') | Select-Object Name, ReturnType | Format-Table -AutoSize
