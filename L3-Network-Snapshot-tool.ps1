# Network Snapshot Tool
# Author: Bradley Mclaughlan
# Description: Collects key network details from a Windows endpoint

$hostname = $env:COMPUTERNAME
$timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

# Public IP services
$publicIpServices = @(
    "https://api.ipify.org",
    "https://ifconfig.me/ip",
    "https://ident.me"
)

# Geo/ISP lookup service
$ispLookupUrl = "http://ip-api.com/json/"

function Get-PublicIP {
    param (
        [string[]]$Services
    )

    foreach ($service in $Services) {
        try {
            $ip = (Invoke-RestMethod -Uri $service -TimeoutSec 10).ToString().Trim()
            if ($ip -match '^(?:\d{1,3}\.){3}\d{1,3}$|:') {
                return $ip
            }
        }
        catch {
            continue
        }
    }

    return $null
}

function Get-PrimaryAdapterInfo {
    $config = Get-NetIPConfiguration | Where-Object {
        $_.IPv4Address -and $_.NetAdapter.Status -eq "Up"
    } | Select-Object -First 1

    if (-not $config) {
        return $null
    }

    $adapter = Get-NetAdapter -InterfaceIndex $config.InterfaceIndex -ErrorAction SilentlyContinue

    [PSCustomObject]@{
        InterfaceAlias = $config.InterfaceAlias
        LocalIP        = $config.IPv4Address.IPAddress
        Gateway        = if ($config.IPv4DefaultGateway) { $config.IPv4DefaultGateway.NextHop } else { $null }
        DnsServers     = if ($config.DNSServer.ServerAddresses) { $config.DNSServer.ServerAddresses -join ", " } else { $null }
        MACAddress     = if ($adapter) { $adapter.MacAddress } else { $null }
    }
}

function Get-ISPInfo {
    param (
        [string]$PublicIP,
        [string]$LookupUrl
    )

    if (-not $PublicIP) {
        return $null
    }

    try {
        $response = Invoke-RestMethod -Uri ($LookupUrl + $PublicIP) -TimeoutSec 10

        if ($response.status -eq "success") {
            return [PSCustomObject]@{
                ISP      = $response.isp
                Org      = $response.org
                AS       = $response.as
                Country  = $response.country
                Region   = $response.regionName
                City     = $response.city
                Timezone = $response.timezone
            }
        }
    }
    catch {
        return $null
    }

    return $null
}

$publicIP = Get-PublicIP -Services $publicIpServices
$adapterInfo = Get-PrimaryAdapterInfo
$ispInfo = Get-ISPInfo -PublicIP $publicIP -LookupUrl $ispLookupUrl

$result = [PSCustomObject]@{
    Timestamp      = $timestamp
    Hostname       = $hostname
    Interface      = if ($adapterInfo) { $adapterInfo.InterfaceAlias } else { $null }
    PublicIP       = $publicIP
    LocalIP        = if ($adapterInfo) { $adapterInfo.LocalIP } else { $null }
    Gateway        = if ($adapterInfo) { $adapterInfo.Gateway } else { $null }
    DnsServers     = if ($adapterInfo) { $adapterInfo.DnsServers } else { $null }
    MACAddress     = if ($adapterInfo) { $adapterInfo.MACAddress } else { $null }
    ISP            = if ($ispInfo) { $ispInfo.ISP } else { $null }
    Organization   = if ($ispInfo) { $ispInfo.Org } else { $null }
    AutonomousSystem = if ($ispInfo) { $ispInfo.AS } else { $null }
    Country        = if ($ispInfo) { $ispInfo.Country } else { $null }
    Region         = if ($ispInfo) { $ispInfo.Region } else { $null }
    City           = if ($ispInfo) { $ispInfo.City } else { $null }
    Timezone       = if ($ispInfo) { $ispInfo.Timezone } else { $null }
}

$result | Format-List