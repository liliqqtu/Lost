# 查看 FEBuilder 的魔法图像工具方法及其静态或实例属性。

$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$t = $asm.GetType('FEBuilderGBA.ImageUtilMagic')
$t.GetMethods() | Select-Object Name, IsStatic, ReturnType | Format-Table -AutoSize
