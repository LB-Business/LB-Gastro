# Generates the Android platform shell with your installed Flutter SDK.
$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$flutter = Get-Command flutter -ErrorAction Stop
$stageParent = Join-Path ([System.IO.Path]::GetTempPath()) ("lb-gastro-" + [Guid]::NewGuid().ToString("N"))
$stage = Join-Path $stageParent "lb_gastro_admin"
try {
    if (-not (Test-Path (Join-Path $root "android"))) {
        New-Item -ItemType Directory -Path $stageParent | Out-Null
        & $flutter.Source create --platforms=android --org com.lbcodeworks --project-name lb_gastro_admin --no-pub $stage
        if ($LASTEXITCODE -ne 0) { throw "flutter create failed." }
        Copy-Item -Path (Join-Path $stage "android") -Destination $root -Recurse
        if (Test-Path (Join-Path $stage ".metadata")) { Copy-Item (Join-Path $stage ".metadata") $root }
    }
    $manifest = Join-Path $root "android\app\src\main\AndroidManifest.xml"
    $content = Get-Content -LiteralPath $manifest -Raw
    if ($content -notmatch 'android.permission.INTERNET') {
        $content = $content -replace '<application', ('<uses-permission android:name="android.permission.INTERNET" />' + [Environment]::NewLine + '    <application')
    }
    if ($content -notmatch 'android.permission.POST_NOTIFICATIONS') {
        $content = $content -replace '<application', ('<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />' + [Environment]::NewLine + '    <application')
    }
    $content = $content -replace 'android:label="[^"]*"', 'android:label="LB Gastro"'
    # local_auth requires a FragmentActivity and the biometric permission.
    if ($content -notmatch 'android.permission.USE_BIOMETRIC') {
        $content = $content -replace '<application', ('<uses-permission android:name="android.permission.USE_BIOMETRIC" />' + [Environment]::NewLine + '    <application')
    }
    if ($content -match 'android:allowBackup="[^"]*"') {
        $content = $content -replace 'android:allowBackup="[^"]*"', 'android:allowBackup="false"'
    } else {
        $content = $content -replace '<application', '<application android:allowBackup="false"'
    }
    $content = $content -replace 'io.flutter.embedding.android.FlutterActivity', 'io.flutter.embedding.android.FlutterFragmentActivity'
    $src = Join-Path $root "android\app\src\main"
    Get-ChildItem -LiteralPath $src -Recurse -File | Where-Object { $_.Name -in @('MainActivity.kt', 'MainActivity.java') } | ForEach-Object {
        $activity = Get-Content -LiteralPath $_.FullName -Raw
        $activity = $activity -replace '\bFlutterActivity\b', 'FlutterFragmentActivity'
        [System.IO.File]::WriteAllText($_.FullName, $activity, [System.Text.UTF8Encoding]::new($false))
    }
    Get-ChildItem -LiteralPath (Join-Path $src "res") -Recurse -Filter styles.xml -File | ForEach-Object {
        $styles = Get-Content -LiteralPath $_.FullName -Raw
        $styles = $styles -replace '(name="(?:LaunchTheme|NormalTheme)"\s+parent=")[^"]*"', '${1}Theme.AppCompat.DayNight.NoActionBar"'
        [System.IO.File]::WriteAllText($_.FullName, $styles, [System.Text.UTF8Encoding]::new($false))
    }
    # Preserve the existing Gradle, package ID and signing configuration.
    $brandRes = Join-Path $root "branding\android\res"
    $appRes = Join-Path $root "android\app\src\main\res"
    Get-ChildItem -LiteralPath $brandRes -Recurse -File | ForEach-Object {
        $relative = $_.FullName.Substring($brandRes.Length + 1)
        $destination = Join-Path $appRes $relative
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
        Copy-Item -LiteralPath $_.FullName -Destination $destination -Force
    }
    if ($content -match 'android:icon="[^"]*"') {
        $content = $content -replace 'android:icon="[^"]*"', 'android:icon="@mipmap/ic_launcher"'
    } else {
        $content = $content -replace '<application', '<application android:icon="@mipmap/ic_launcher"'
    }
    if ($content -match 'android:roundIcon="[^"]*"') {
        $content = $content -replace 'android:roundIcon="[^"]*"', 'android:roundIcon="@mipmap/ic_launcher_round"'
    } else {
        $content = $content -replace '<application', '<application android:roundIcon="@mipmap/ic_launcher_round"'
    }
    [System.IO.File]::WriteAllText($manifest, $content, [System.Text.UTF8Encoding]::new($false))
    Push-Location $root
    try {
        & $flutter.Source pub get
        if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed." }
        Write-Host "Listo. Ejecuta flutter devices y flutter run." -ForegroundColor Green
    } finally { Pop-Location }
} finally {
    if (Test-Path $stageParent) { Remove-Item $stageParent -Recurse -Force }
}
