Set-Location "E:\FFB"
$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$t = $asm.GetType('FEBuilderGBA.ImageRomAnimeForm')
$t.GetMethods([System.Reflection.BindingFlags]'Static,Instance,Public,NonPublic') | Where-Object { $_.DeclaringType.Name -eq 'ImageRomAnimeForm' } | Select-Object Name, ReturnType | Format-Table -AutoSize
