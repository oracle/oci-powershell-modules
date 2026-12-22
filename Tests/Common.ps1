function GenerateModuleAssemblies {
    param (
        [Parameter(Mandatory = $true)]
        [string]$ModuleName
    )
    Push-Location "$PSScriptRoot/../$ModuleName" -ErrorAction Stop
    try {
        dotnet publish -o assemblies
        if ($LASTEXITCODE -ne 0) { throw "Failed to publish $ModuleName for Pester." }
    } finally {
        Pop-Location
    }
}

function GetTestCompartmentId {
    if ($env:PS_TEST_COMPARTMENT_OCID) {
        return $env:PS_TEST_COMPARTMENT_OCID
    }
    return $env:PS_TEST_TENANCY_OCID
}
