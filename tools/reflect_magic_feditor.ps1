# 列出 FEBuilder 的 FEditor 格式魔法动画创建器接口。

$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$t = $asm.GetType('FEBuilderGBA.ImageUtilMagicFEditor')
$t.GetMethods() | Select-Object Name, IsStatic, ReturnType | Format-Table -AutoSize
