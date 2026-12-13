# 定位本地 FEBuilder 中负责魔法、动画与法术的表单类型。

$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$asm.GetTypes() | Where-Object { $_.BaseType.Name -eq 'Form' -and ($_.Name -like '*Magic*' -or $_.Name -like '*Anime*' -or $_.Name -like '*Spell*') } | Select-Object Name
