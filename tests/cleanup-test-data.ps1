# Removes the throwaway data the test scripts in this folder leave in the LOCAL database:
# every @example.test account, the walk-in customers their laundries made, and their shops, orders,
# coins, wallets and notifications. Real accounts (the @elaundry.test ones and any others) are kept.
#
#   .\tests\cleanup-test-data.ps1           counts what would go, deletes nothing
#   .\tests\cleanup-test-data.ps1 -Apply    backs up the database, then deletes it all in one transaction
param(
    [switch]$Apply,
    [string]$Database = 'aspnet-ELaundry.Web-53bc9b9d-9d6a-45d4-8429-2a2761773504',
    [string]$Server = '(localdb)\mssqllocaldb'
)
$ErrorActionPreference = 'Stop'

$c = New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=$Database;Trusted_Connection=True"
$c.Open()
function Run($sql, $tx = $null) { $q = $c.CreateCommand(); $q.CommandTimeout = 600; $q.Transaction = $tx; $q.CommandText = $sql; $t = New-Object System.Data.DataTable; $t.Load($q.ExecuteReader()); $t }

# Who is test data. Walk-ins have no email; they count only if every order they have is at a test laundry.
$pick = @"
CREATE TABLE #T (Id nvarchar(450) PRIMARY KEY);
INSERT #T SELECT Id FROM AspNetUsers WHERE Email LIKE '%@example.test';
INSERT #T SELECT u.Id FROM AspNetUsers u
 WHERE u.Email IS NULL AND EXISTS (SELECT 1 FROM Orders o WHERE o.UserId = u.Id)
   AND NOT EXISTS (SELECT 1 FROM Orders o WHERE o.UserId = u.Id AND (o.ServicerId IS NULL OR o.ServicerId NOT IN (SELECT Id FROM #T)));
CREATE TABLE #O (Id uniqueidentifier PRIMARY KEY);
INSERT #O SELECT o.Id FROM Orders o WHERE o.UserId IN (SELECT Id FROM #T) OR o.ServicerId IN (SELECT Id FROM #T);
"@

$count = @"
SELECT
 (SELECT COUNT(*) FROM #T) accounts,
 (SELECT COUNT(*) FROM Shops WHERE LaundryId IN (SELECT Id FROM #T)) laundries,
 (SELECT COUNT(*) FROM ShopItems WHERE LaundryId IN (SELECT Id FROM #T)) laundryPrices,
 (SELECT COUNT(*) FROM #O) orders,
 (SELECT COUNT(*) FROM Orders WHERE Id IN (SELECT Id FROM #O) AND UserId NOT IN (SELECT Id FROM #T)) ordersOfRealCustomers;
"@

$delete = @"
DELETE FROM OrderDetail WHERE OrdersId IN (SELECT Id FROM #O);
DELETE FROM ItemPhotos WHERE OrderId IN (SELECT Id FROM #O) OR UserId IN (SELECT Id FROM #T);
DELETE FROM RouteTransfers WHERE OrderId IN (SELECT Id FROM #O) OR LaundryId IN (SELECT Id FROM #T);
DELETE FROM ShopRatings WHERE OrderId IN (SELECT Id FROM #O) OR LaundryId IN (SELECT Id FROM #T);
DELETE FROM Orders WHERE Id IN (SELECT Id FROM #O);
DELETE FROM Address WHERE UserId IN (SELECT Id FROM #T);
DELETE FROM PaymentAccounts WHERE UserId IN (SELECT Id FROM #T);
UPDATE AspNetUsers SET InvitedById = NULL WHERE InvitedById IN (SELECT Id FROM #T);
DELETE FROM AspNetUsers WHERE Id IN (SELECT Id FROM #T);
"@

Run $pick | Out-Null
$n = Run $count
$n | Format-List | Out-String | Write-Host
if ($n.ordersOfRealCustomers -gt 0) { Write-Host "Includes $($n.ordersOfRealCustomers) order(s) real customers placed at test laundries." }

if (-not $Apply) { Write-Host 'Nothing deleted. Run again with -Apply to delete it.'; $c.Close(); return }

$backup = Join-Path ([Environment]::GetFolderPath('UserProfile')) ("elaundry-before-cleanup-{0:yyyyMMdd-HHmmss}.bak" -f (Get-Date))
Run "BACKUP DATABASE [$Database] TO DISK = N'$backup' WITH COPY_ONLY, INIT" | Out-Null
Write-Host "Backup: $backup"

$tx = $c.BeginTransaction()
try { Run $delete $tx | Out-Null; $tx.Commit(); Write-Host 'Deleted.' }
catch { $tx.Rollback(); Write-Host "Nothing deleted, it failed: $($_.Exception.Message)"; throw }
finally { $c.Close() }
