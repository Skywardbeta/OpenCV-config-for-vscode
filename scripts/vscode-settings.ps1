function Get-JsonShape([string]$Text) {
    # Comments and trailing commas become spaces, so offsets in the result still match the original text.
    $chars = $Text.ToCharArray()
    $depth = New-Object int[] ($chars.Length + 1)
    $level = 0
    $i = 0
    while ($i -lt $chars.Length) {
        $depth[$i] = $level
        $c = $chars[$i]
        $next = if ($i + 1 -lt $chars.Length) { $chars[$i + 1] } else { [char]0 }
        if ($c -eq '"') {
            $i++
            while ($i -lt $chars.Length -and $chars[$i] -ne '"') {
                if ($chars[$i] -eq '\') { $i++ }
                $i++
            }
        } elseif ($c -eq '/' -and $next -eq '/') {
            while ($i -lt $chars.Length -and $chars[$i] -ne "`n") { $chars[$i] = ' '; $i++ }
            continue
        } elseif ($c -eq '/' -and $next -eq '*') {
            $end = $Text.IndexOf('*/', $i + 2)
            $end = if ($end -lt 0) { $chars.Length } else { $end + 2 }
            for (; $i -lt $end; $i++) { if ($chars[$i] -ne "`n" -and $chars[$i] -ne "`r") { $chars[$i] = ' ' } }
            continue
        } elseif ($c -eq '{' -or $c -eq '[') {
            $level++
        } elseif ($c -eq '}' -or $c -eq ']') {
            $level--
        }
        $i++
    }
    $blanked = [regex]::Replace((-join $chars), ',(?=\s*[}\]])', ' ')
    [pscustomobject]@{ Text = $blanked; Depth = $depth }
}

function Read-JsoncFile([string]$Path) {
    $shape = Get-JsonShape ([IO.File]::ReadAllText($Path))
    if (-not $shape.Text.Trim()) { return [pscustomobject]@{} }
    $value = $shape.Text | ConvertFrom-Json
    if ($value -isnot [pscustomobject]) { throw "$Path does not contain a JSON object." }
    $value
}

function Get-VSCodeSetting([string]$Path, [string]$Key) {
    if (-not [IO.File]::Exists($Path)) { return $null }
    try { (Read-JsoncFile $Path).$Key } catch { $null }
}

function Set-VSCodeSetting([string]$Path, [string]$Key, [string]$Value) {
    $entry = "$(ConvertTo-Json $Key): $(ConvertTo-Json $Value)"
    $original = if ([IO.File]::Exists($Path)) { [IO.File]::ReadAllText($Path) } else { $null }
    $shape = Get-JsonShape "$original"
    if (-not $shape.Text.Trim()) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
        $kept = if ("$original".Trim()) { "$($original.TrimEnd())`n" } else { '' }
        [IO.File]::WriteAllText($Path, "$kept{`n    $entry`n}`n")
    } else {
        try { [void](Read-JsoncFile $Path) } catch { return $false }
        $pattern = '"' + [regex]::Escape($Key) + '"\s*:\s*(?<value>"(?:[^"\\]|\\.)*"|[^,}\s]+)'
        $match = [regex]::Matches($shape.Text, $pattern) | Where-Object { $shape.Depth[$_.Index] -eq 1 } |
            Select-Object -First 1
        if ($match) {
            $old = $match.Groups['value']
            $updated = $original.Substring(0, $old.Index) + (ConvertTo-Json $Value) + $original.Substring($old.Index + $old.Length)
        } else {
            $open = $shape.Text.IndexOf('{')
            $empty = $shape.Text.Substring($open + 1).Trim().StartsWith('}')
            $insert = if ($empty) { "`n    $entry`n" } else { "`n    $entry," }
            $updated = $original.Substring(0, $open + 1) + $insert + $original.Substring($open + 1)
        }
        [IO.File]::WriteAllText($Path, $updated)
    }
    if ((Get-VSCodeSetting $Path $Key) -eq $Value) { return $true }
    if ($null -eq $original) { [IO.File]::Delete($Path) } else { [IO.File]::WriteAllText($Path, $original) }
    $false
}
