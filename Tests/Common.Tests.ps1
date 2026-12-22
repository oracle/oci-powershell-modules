BeforeAll {
    GenerateModuleAssemblies "Common"
    GenerateModuleAssemblies "Objectstorage"
    Import-Module $PSScriptRoot/../Common/OCI.PSModules.Common.psd1
    Import-Module $PSScriptRoot/../Objectstorage/OCI.PSModules.Objectstorage.psd1
}

function SampleOciCmdlet {
    try {
        Get-OCIObjectStorageBucketsList -Namespace "DummyCompartment" -Compartment "DummyCompartment" -AuthType ResourcePrincipal -Region $env:PS_TEST_REGION
    }
    catch {

    }
}

Describe "ReduceHistorySize" {

    It "Verify reduced size" {
        $CurrentSize = Get-OCICmdletHistory -Size
        $ReducedSize = 3
        Set-OCICmdletHistory -Size $ReducedSize
        Get-OCICmdletHistory -Size | Should -BeExactly $ReducedSize

        # Reset the size
        Set-OCICmdletHistory -Size $CurrentSize
    }
}

Describe "ClearHistory" {
    for ($i = 1 ; $i -le $CurrentSize; $i++) {
        SampleOciCmdlet
    }
    
    It "Verify clear history empty response" {
        $resp = Clear-OCICmdletHistory
        $resp | Should -BeNullOrEmpty
    }
   
    It "History count should be zero" {
        $history = Get-OCICmdletHistory
        $history.Count | Should -Be 0
    }
}

Describe "BouncyCastle key compatibility" {
    BeforeAll {
        $KeyPair = [Oci.PSModules.Common.Cmdlets.ClientManagement.KeyUtils]::GenerateKeyPair()
        $Fingerprint = [Oci.PSModules.Common.Cmdlets.ClientManagement.KeyUtils]::GetPublicKeyFingerprint($KeyPair)
        $PassPhrase = "test-only-passphrase"

        function Read-TestKeyPair {
            param([string]$Path, [AllowNull()]$Password)

            $SupplierType = [Oci.PSModules.Common.Cmdlets.ClientManagement.KeyUtils].Assembly.GetType(
                "Oci.PSModules.Common.Cmdlets.ClientManagement.FileKeySupplier", $true)
            $Supplier = [Activator]::CreateInstance($SupplierType, [object[]]@($Path, $Password))
            try {
                $SupplierType.GetMethod("GetKeyPair").Invoke($Supplier, $null)
            }
            catch {
                throw $_.Exception.GetBaseException()
            }
        }
    }

    It "Loads the BouncyCastle assembly required by the module manifest" {
        $KeyPair.GetType().Assembly.GetName().Name | Should -Be "BouncyCastle.Cryptography"
        $Manifest = Import-PowerShellDataFile $PSScriptRoot/../Common/OCI.PSModules.Common.psd1
        $Manifest.RequiredAssemblies | Should -Contain "assemblies/BouncyCastle.Cryptography.dll"
        $Manifest.RequiredAssemblies | Should -Not -Contain "assemblies/BouncyCastle.Crypto.dll"
    }

    It "Reads an unencrypted PEM key" {
        $Path = Join-Path $TestDrive "plain.pem"
        [Oci.PSModules.Common.Cmdlets.ClientManagement.KeyUtils]::WritePEMKeyToFile($Path, $KeyPair.Private) | Out-Null
        $ReadPair = Read-TestKeyPair $Path $null
        [Oci.PSModules.Common.Cmdlets.ClientManagement.KeyUtils]::GetPublicKeyFingerprint($ReadPair) | Should -Be $Fingerprint
    }

    It "Reads the same encrypted PEM key in PowerShell and the .NET SDK" {
        $Path = Join-Path $TestDrive "encrypted.pem"
        [Oci.PSModules.Common.Cmdlets.ClientManagement.KeyUtils]::WritePEMKeyToFile($Path, $KeyPair.Private, $PassPhrase) | Out-Null
        $ReadPair = Read-TestKeyPair $Path $PassPhrase
        [Oci.PSModules.Common.Cmdlets.ClientManagement.KeyUtils]::GetPublicKeyFingerprint($ReadPair) | Should -Be $Fingerprint
        $SdkSupplier = [Oci.Common.Auth.PrivateKeySupplier]::new((Get-Content -Raw $Path), $PassPhrase)
        $SdkSupplier.GetKey().Modulus.Equals($KeyPair.Private.Modulus) | Should -BeTrue
    }

    It "Reports a missing passphrase for an encrypted PEM key" {
        $Path = Join-Path $TestDrive "missing-passphrase.pem"
        [Oci.PSModules.Common.Cmdlets.ClientManagement.KeyUtils]::WritePEMKeyToFile($Path, $KeyPair.Private, $PassPhrase) | Out-Null
        { Read-TestKeyPair $Path $null } | Should -Throw "*Private key is encrypted with a pass phrase*"
    }

    It "Rejects an incorrect passphrase" {
        $Path = Join-Path $TestDrive "incorrect-passphrase.pem"
        [Oci.PSModules.Common.Cmdlets.ClientManagement.KeyUtils]::WritePEMKeyToFile($Path, $KeyPair.Private, $PassPhrase) | Out-Null
        { Read-TestKeyPair $Path "incorrect-test-passphrase" } | Should -Throw
    }
}
