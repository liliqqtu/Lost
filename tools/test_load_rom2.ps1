Set-Location "E:\FFB"
[System.IO.Directory]::SetCurrentDirectory("E:\FFB")
$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$program = $asm.GetType('FEBuilderGBA.Program')
$romType = $asm.GetType('FEBuilderGBA.ROM')

# 创建 Config
$configType = $asm.GetType('FEBuilderGBA.Config')
$config = [System.Activator]::CreateInstance($configType)
$program.GetProperty('Config').SetValue($null, $config, $null)

# 创建 ROM
$rom = [System.Activator]::CreateInstance($romType)
$ver = ""
$rom.Load("E:\FFB\ROM\fire-emblem-sacred-stones-cn.gba", [ref]$ver)
$program.GetProperty('ROM').SetValue($null, $rom, $null)

Write-Output "ROM Loaded: $($rom.RomInfo.VersionToFilename), Title: $($rom.RomInfo.Title)"
