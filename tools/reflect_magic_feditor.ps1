$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$t = $asm.GetType('FEBuilderGBA.ImageUtilMagicFEditor')
$t.GetMethods() | Select-Object Name, IsStatic, ReturnType | Format-Table -AutoSize
