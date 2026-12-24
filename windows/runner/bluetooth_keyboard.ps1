param([Parameter(Mandatory=$true)][int]$ParentProcessId, [switch]$HardwareOnly, [int]$RequestId=0, [string]$ResumeAddress="")
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
try {
    Add-Type -Path (Join-Path $PSScriptRoot 'BluetoothKeyboard.cs') -ReferencedAssemblies @('System.dll', 'System.Core.dll')
    if ($HardwareOnly) {
        try {
            $os=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
            [Console]::Out.WriteLine('LOG|HARDWARE Windows build ' + $os.CurrentBuildNumber + '.' + $os.UBR)
            Get-CimInstance Win32_PnPSignedDriver -Filter "DeviceClass='BLUETOOTH'" -OperationTimeoutSec 5 | ForEach-Object { [Console]::Out.WriteLine('LOG|HARDWARE Driver ' + (($_.DeviceName + ' / ' + $_.DriverVersion) -replace '[|\r\n]',' ')) }
        } catch { [Console]::Out.WriteLine('LOG|HARDWARE Driver inventory unavailable: ' + ($_.Exception.Message -replace '[|\r\n]',' ')) }
        [DeviceController.BluetoothKeyboard]::CheckHardware()
        [Console]::Out.WriteLine('STATE|status=idle|message=Hardware check complete. Results recorded in PC diagnostics.')
        [Console]::Out.WriteLine('ACK|id=' + $RequestId + '|ok=1')
    } else { [DeviceController.BluetoothKeyboard]::Run($ParentProcessId, $ResumeAddress) }
} catch {
    $detail = ($_.Exception.ToString() -replace '[\r\n|]', ' ')
    [Console]::Out.WriteLine('STATE|status=error|message=Windows Bluetooth helper failed: ' + $detail)
    exit 1
}
