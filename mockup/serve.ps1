# Serves this folder at http://localhost:8137 (this computer only).
$root = [IO.Path]::GetFullPath($PSScriptRoot)
$types = @{ '.html' = 'text/html; charset=utf-8'; '.css' = 'text/css; charset=utf-8'; '.js' = 'text/javascript; charset=utf-8' }
$l = New-Object Net.HttpListener
$l.Prefixes.Add('http://localhost:8137/')
$l.Start()
Write-Host 'nOS mockup: http://localhost:8137'
while ($l.IsListening) {
  $c = $l.GetContext()
  try {
    $name = [IO.Path]::GetFileName($c.Request.Url.LocalPath)
    if (-not $name) { $name = 'index.html' }
    $file = Join-Path $root $name
    $type = $types[[IO.Path]::GetExtension($name)]
    if ($type -and [IO.File]::Exists($file)) {
      $bytes = [IO.File]::ReadAllBytes($file)
      $c.Response.ContentType = $type
      $c.Response.Headers['Cache-Control'] = 'no-store'
      $c.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    } else { $c.Response.StatusCode = 404 }
  } catch { Write-Host $_ } finally { $c.Response.Close() }
}
