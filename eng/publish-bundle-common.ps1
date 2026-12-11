function Get-CiPublishBundleFacts([string]$ExecutablePath, [string]$HostModelPath, [switch]$IncludeDeps) {
    $ErrorActionPreference='Stop'
    $exe=Get-Item -LiteralPath $ExecutablePath -Force -ErrorAction Stop
    if ($exe.PSIsContainer -or ($exe.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'PUBLISH_BUNDLE_INVALID' }
    $parent=$exe.Directory
    while ($null -ne $parent) { if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'PUBLISH_BUNDLE_INVALID' }; $parent=$parent.Parent }
    if (-not (Test-Path -LiteralPath $HostModelPath -PathType Leaf)) { throw 'PUBLISH_HOSTMODEL_MISSING' }
    Add-Type -Path $HostModelPath -ErrorAction Stop
    if (-not [string]::Equals([IO.Path]::GetFullPath([Microsoft.NET.HostModel.Bundle.Bundler].Assembly.Location),[IO.Path]::GetFullPath($HostModelPath),[StringComparison]::OrdinalIgnoreCase)) { throw 'PUBLISH_HOSTMODEL_MISMATCH' }
    $offset=0L
    if (-not [Microsoft.NET.HostModel.Bundle.Bundler]::IsBundle($exe.FullName,[ref]$offset) -or $offset -le 0 -or $offset -ge $exe.Length) { throw 'PUBLISH_NOT_BUNDLE' }
    $stream=[IO.File]::Open($exe.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    $reader=[IO.BinaryReader]::new($stream,[Text.UTF8Encoding]::new($false,$true),$true)
    try {
        if ($reader.ReadUInt16() -ne 0x5A4D) { throw 'PUBLISH_PE_INVALID' }
        $stream.Position=60; $peOffset=$reader.ReadInt32()
        if ($peOffset -lt 64 -or $peOffset -gt 1048576 -or ($peOffset+6) -gt $stream.Length) { throw 'PUBLISH_PE_INVALID' }
        $stream.Position=$peOffset
        if ($reader.ReadUInt32() -ne 0x00004550 -or $reader.ReadUInt16() -ne 0x8664) { throw 'PUBLISH_ARCH_INVALID' }
        if (($stream.Length-$offset) -gt 16777216) { throw 'PUBLISH_MANIFEST_INVALID' }
        $stream.Position=$offset
        $major=$reader.ReadUInt32();$minor=$reader.ReadUInt32();$count=$reader.ReadInt32()
        if ($major -ne 6 -or $minor -ne 0 -or $count -lt 1 -or $count -gt 10000) { throw 'PUBLISH_MANIFEST_INVALID' }
        $idLength=$reader.Read7BitEncodedInt()
        if ($idLength -lt 1 -or $idLength -gt 128 -or ($stream.Position+$idLength) -gt $stream.Length) { throw 'PUBLISH_MANIFEST_INVALID' }
        $null=$reader.ReadBytes($idLength)
        $depsOffset=$reader.ReadInt64();$depsSize=$reader.ReadInt64();$runtimeOffset=$reader.ReadInt64();$runtimeSize=$reader.ReadInt64();$null=$reader.ReadUInt64()
        if ($depsOffset -le 0 -or $depsSize -le 0 -or $depsSize -gt 16777216 -or $depsOffset -gt ($offset-$depsSize) -or $runtimeOffset -le 0 -or $runtimeSize -le 0 -or $runtimeSize -gt 1048576 -or $runtimeOffset -gt ($offset-$runtimeSize)) { throw 'PUBLISH_MANIFEST_INVALID' }
        $names=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        for($i=0;$i -lt $count;$i++) {
            $itemOffset=$reader.ReadInt64();$itemSize=$reader.ReadInt64();$compressed=$reader.ReadInt64();$null=$reader.ReadByte();$nameLength=$reader.Read7BitEncodedInt()
            if ($nameLength -lt 1 -or $nameLength -gt 1024 -or ($stream.Position+$nameLength) -gt $stream.Length -or $itemOffset -lt 0 -or $itemSize -lt 0 -or $compressed -lt 0 -or $itemOffset -gt $offset) { throw 'PUBLISH_MANIFEST_INVALID' }
            $name=[Text.UTF8Encoding]::new($false,$true).GetString($reader.ReadBytes($nameLength))
            if (-not $names.Add($name)) { throw 'PUBLISH_MANIFEST_INVALID' }
        }
        if (-not $names.Contains('System.Private.CoreLib.dll') -or -not $names.Contains('PresentationFramework.dll')) { throw 'PUBLISH_RUNTIME_CONTENT_MISSING' }
        $stream.Position=$depsOffset; $depsText=[Text.UTF8Encoding]::new($false,$true).GetString($reader.ReadBytes([int]$depsSize))
        $deps=$depsText | ConvertFrom-Json -ErrorAction Stop
        $target=[string]$deps.runtimeTarget.name
        $targetProperty=$deps.targets.PSObject.Properties[$target]
        if ($null -eq $targetProperty -or $target -cnotmatch '^\.NETCoreApp,Version=v10\.0/win-x64$') { throw 'PUBLISH_DEPS_INVALID' }
        $entries=@($targetProperty.Value.PSObject.Properties | Where-Object Name -like 'PDF2HWP/*')
        if ($entries.Count -ne 1) { throw 'PUBLISH_DEPS_INVALID' }
        $core=[string]$entries[0].Value.dependencies.'runtimepack.Microsoft.NETCore.App.Runtime.win-x64'
        $desktop=[string]$entries[0].Value.dependencies.'runtimepack.Microsoft.WindowsDesktop.App.Runtime.win-x64'
        if ($core -cne '10.0.15' -or $desktop -cne '10.0.15') { throw 'PUBLISH_RUNTIME_MISMATCH' }
        $stream.Position=$runtimeOffset; $runtimeText=[Text.UTF8Encoding]::new($false,$true).GetString($reader.ReadBytes([int]$runtimeSize))
        $runtime=$runtimeText | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $runtime.runtimeOptions -or $runtime.runtimeOptions.tfm -cne 'net10.0' -or $runtime.runtimeOptions.PSObject.Properties['framework'] -or $runtime.runtimeOptions.PSObject.Properties['frameworks']) { throw 'PUBLISH_RUNTIME_CONFIG_INVALID' }
        $facts=[ordered]@{singleFile=$true;selfContained=$true;architecture='win-x64';coreRuntime=$core;desktopRuntime=$desktop}
        if ($IncludeDeps) { $facts.embeddedDeps=$deps }
        [pscustomobject]$facts
    } finally { $reader.Dispose();$stream.Dispose() }
}
