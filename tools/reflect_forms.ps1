$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$asm.GetTypes() | Where-Object { $_.BaseType.Name -eq 'Form' -and ($_.Name -like '*Magic*' -or $_.Name -like '*Anime*' -or $_.Name -like '*Spell*') } | Select-Object Name
