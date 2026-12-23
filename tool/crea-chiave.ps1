# Crea la chiave con cui firmare CardWatch. Va eseguito una volta sola.
#
#   powershell -ExecutionPolicy Bypass -File tool\crea-chiave.ps1
#
# Produce due file fuori dal repository. Conservali: senza la chiave non si
# possono piu' pubblicare aggiornamenti per chi ha gia' installato l'app.
param([string]$Folder = (Join-Path $HOME 'CardWatch-chiave'))
$ErrorActionPreference = 'Stop'

$candidates = @(
    (Get-Command keytool -ErrorAction SilentlyContinue).Source
    if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME 'bin/keytool.exe' }
    if ($env:ProgramFiles) {
        Join-Path $env:ProgramFiles 'Android/Android Studio/jbr/bin/keytool.exe'
    }
)
$keytool = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $keytool) {
    throw 'keytool non trovato: installa Android Studio o un JDK e riprova.'
}

$keystore = Join-Path $Folder 'cardwatch.jks'
$secrets = Join-Path $Folder 'secrets-github.txt'
if (Test-Path $keystore) { throw "La chiave esiste gia': $keystore" }
New-Item -ItemType Directory -Force $Folder | Out-Null

$bytes = New-Object byte[] 24
$random = [Security.Cryptography.RandomNumberGenerator]::Create()
$random.GetBytes($bytes)
$password = [BitConverter]::ToString($bytes).Replace('-', '').ToLower()

# Passata come variabile, cosi' non compare fra i processi del computer.
$env:CARDWATCH_KEY_PASSWORD = $password
$ErrorActionPreference = 'Continue'
& $keytool -genkeypair -keystore $keystore -storetype PKCS12 -alias cardwatch `
    -keyalg RSA -keysize 4096 -validity 10950 -dname 'CN=CardWatch' `
    '-storepass:env' CARDWATCH_KEY_PASSWORD
$exit = $LASTEXITCODE
Remove-Item Env:CARDWATCH_KEY_PASSWORD
$ErrorActionPreference = 'Stop'
if ($exit -ne 0) { throw 'keytool non ha creato la chiave.' }

$encoded = [Convert]::ToBase64String([IO.File]::ReadAllBytes($keystore))
[IO.File]::WriteAllText($secrets, @"
CARDWATCH_KEY_PASSWORD
$password

CARDWATCH_KEYSTORE
$encoded
"@)

Write-Host "Fatto. In $Folder trovi:"
Write-Host '- cardwatch.jks: la chiave, da allegare a KeePass'
Write-Host '- secrets-github.txt: i due valori da copiare nei Secrets di GitHub'
Write-Host 'Dopo averli copiati elimina secrets-github.txt. Non caricarli mai nel repository.'
