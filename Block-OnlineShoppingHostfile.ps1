# Block major online shopping sites via hosts file
# Run as SYSTEM or Administrator

$hostsPath = "C:\Windows\System32\drivers\etc\hosts"
$redirectIp = "10.10.2.10"

$domains = @(
    "amazon.com",
    "www.amazon.com",
    "smile.amazon.com",
    "amazon.co.uk",
    "www.amazon.co.uk",
    "ebay.com",
    "www.ebay.com",
    "walmart.com",
    "www.walmart.com",
    "target.com",
    "www.target.com",
    "bestbuy.com",
    "www.bestbuy.com",
    "etsy.com",
    "www.etsy.com",
    "aliexpress.com",
    "www.aliexpress.com",
    "newegg.com",
    "www.newegg.com",
    "shopify.com",
    "www.shopify.com",
    "bathandbodyworks.com",
    "www.bathandbodyworks.com",
    "jcpenney.com",
    "www.jcpenney.com",
    "scheels.com",
    "www.scheels.com"
)

foreach ($domain in $domains) {
    $entry = "$redirectIp $domain"
    Add-Content -Path $hostsPath -Value $entry -Force
    Write-Host "Added: $entry"
}

Write-Host "Done. Flushing DNS..."
ipconfig /flushdns | Out-Null
Write-Host "Hosts file updated."
