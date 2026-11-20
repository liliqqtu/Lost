$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$asm.GetTypes() | Where-Object { $_.Name -like '*Spell*' -or $_.Name -like '*Magic*' } | Select-Object -First 30 Name
