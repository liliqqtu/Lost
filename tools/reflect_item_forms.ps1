# 找出 FEBuilder 中与道具、道具效果或道具动画相关的表单。

$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$asm.GetTypes() | Where-Object { $_.Name -like '*ItemEffect*' -or $_.Name -like '*ItemAnime*' -or $_.Name -like '*Item*' -and $_.BaseType.Name -eq 'Form' } | Select-Object Name
