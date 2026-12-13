# 列出 FEBuilder 的 CSA 魔法动画创建器接口。

$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$t = $asm.GetType('FEBuilderGBA.ImageUtilMagicCSACreator')
$t.GetMethods() | Select-Object Name, IsStatic, ReturnType | Format-Table -AutoSize
