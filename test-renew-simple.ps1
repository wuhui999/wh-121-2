$baseUrl = "http://localhost:3001/api"

Write-Host "=== Renewal Feature Test ===" -ForegroundColor Cyan
Write-Host ""

# 1. Login
Write-Host "1. Login (admin/admin123)" -ForegroundColor Yellow
$loginBody = @{
    username = "admin"
    password = "admin123"
} | ConvertTo-Json

$loginResponse = Invoke-WebRequest -Uri "$baseUrl/auth/login" -Method POST -ContentType "application/json" -Body $loginBody
$loginData = $loginResponse.Content | ConvertFrom-Json
$token = $loginData.data.token
$headers = @{ Authorization = "Bearer $token" }
Write-Host "   Login OK" -ForegroundColor Green
Write-Host ""

# 2. Get equipments
Write-Host "2. Get equipments" -ForegroundColor Yellow
$eqResponse = Invoke-WebRequest -Uri "$baseUrl/equipments" -Headers $headers
$eqData = $eqResponse.Content | ConvertFrom-Json
$equipments = $eqData.data
$eq1 = $equipments[0]
Write-Host "   Equipment: $($eq1.equipment_no), daily rent: ¥$($eq1.daily_rent)" -ForegroundColor Green
Write-Host ""

# ==============================================
# Test 1: Successful Renewal
# ==============================================
Write-Host "=== Test 1: Successful Renewal ===" -ForegroundColor Cyan
Write-Host ""

# 3. Create order A
Write-Host "3. Create order A (2026-06-10 to 2026-06-12, 2 days)" -ForegroundColor Yellow
$orderBodyA = @{
    equipment_id = $eq1.id
    start_date = "2026-06-10"
    end_date = "2026-06-12"
    customer_id = 4
    remark = "Test renewal order A"
} | ConvertTo-Json

$orderResponseA = Invoke-WebRequest -Uri "$baseUrl/orders" -Method POST -ContentType "application/json" -Headers $headers -Body $orderBodyA
$orderDataA = $orderResponseA.Content | ConvertFrom-Json
$orderA = $orderDataA.data
Write-Host "   Order A created, rent: ¥$($orderA.total_rent), days: $($orderA.days)" -ForegroundColor Green
if ($orderA.days -ne 2) { Write-Host "   FAIL: Expected 2 days" -ForegroundColor Red; exit 1 }
$expectedRent = 2 * $eq1.daily_rent
if ([math]::Abs($orderA.total_rent - $expectedRent) -gt 0.01) { Write-Host "   FAIL: Wrong rent" -ForegroundColor Red; exit 1 }
Write-Host "   Rent calculation OK" -ForegroundColor Green
Write-Host ""

# 4. Confirm order A
Write-Host "4. Confirm order A" -ForegroundColor Yellow
$confirmResponseA = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)/confirm" -Method PUT -Headers $headers
$confirmDataA = $confirmResponseA.Content | ConvertFrom-Json
if ($confirmDataA.data.status -ne "confirmed") { Write-Host "   FAIL" -ForegroundColor Red; exit 1 }
Write-Host "   Confirm OK" -ForegroundColor Green
Write-Host ""

# 5. Lend order A
Write-Host "5. Lend order A" -ForegroundColor Yellow
$lendingBodyA = @{
    order_id = $orderA.id
    appearance = "Good condition"
    accessories = '["Battery x1", "Charger x1", "Strap x1"]'
    deposit_received = $orderA.deposit
    handler_id = 1
    remark = "Normal lending"
} | ConvertTo-Json

$lendingResponseA = Invoke-WebRequest -Uri "$baseUrl/lendings" -Method POST -ContentType "application/json" -Headers $headers -Body $lendingBodyA
$lendingDataA = $lendingResponseA.Content | ConvertFrom-Json
if (!$lendingDataA.success) { Write-Host "   FAIL" -ForegroundColor Red; exit 1 }
Write-Host "   Lend OK, status: lent" -ForegroundColor Green
Write-Host ""

# 6. Renew order A
Write-Host "6. Renew order A (extend to 2026-06-15, total 5 days)" -ForegroundColor Yellow
$renewBodyA = @{
    new_end_date = "2026-06-15"
    remark = "Customer needs 3 more days"
} | ConvertTo-Json

$renewResponseA = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)/renew" -Method PUT -ContentType "application/json" -Headers $headers -Body $renewBodyA
$renewDataA = $renewResponseA.Content | ConvertFrom-Json
Write-Host "   Renewal successful!" -ForegroundColor Green
Write-Host "   New days: $($renewDataA.data.order.days), new rent: ¥$($renewDataA.data.order.total_rent)"
Write-Host "   Additional rent: ¥$($renewDataA.data.additional_rent)"
if ($renewDataA.data.order.days -ne 5) { Write-Host "   FAIL: Expected 5 days" -ForegroundColor Red; exit 1 }
if ($renewDataA.data.order.end_date -ne "2026-06-15") { Write-Host "   FAIL: Wrong end date" -ForegroundColor Red; exit 1 }
$expectedNewRent = 5 * $eq1.daily_rent
if ([math]::Abs($renewDataA.data.order.total_rent - $expectedNewRent) -gt 0.01) { Write-Host "   FAIL: Wrong new rent" -ForegroundColor Red; exit 1 }
$expectedAdditional = 3 * $eq1.daily_rent
if ([math]::Abs($renewDataA.data.additional_rent - $expectedAdditional) -gt 0.01) { Write-Host "   FAIL: Wrong additional rent" -ForegroundColor Red; exit 1 }
Write-Host "   Renewal calculation OK" -ForegroundColor Green
Write-Host ""

# 7. Verify renewal record
Write-Host "7. Verify renewal record" -ForegroundColor Yellow
if ($renewDataA.data.renewals -and $renewDataA.data.renewals.Count -eq 1) {
    $renewal = $renewDataA.data.renewals[0]
    Write-Host "   Renewal record exists" -ForegroundColor Green
    Write-Host "   Old days: $($renewal.old_days) -> New days: $($renewal.new_days)"
    Write-Host "   Old end: $($renewal.old_end_date) -> New end: $($renewal.new_end_date)"
    Write-Host "   Handler: $($renewal.handler_name)"
    if ($renewal.old_days -ne 2 -or $renewal.new_days -ne 5) { Write-Host "   FAIL: Wrong days" -ForegroundColor Red; exit 1 }
    if ($renewal.old_end_date -ne "2026-06-12" -or $renewal.new_end_date -ne "2026-06-15") { Write-Host "   FAIL: Wrong dates" -ForegroundColor Red; exit 1 }
    if ([math]::Abs($renewal.additional_rent - $expectedAdditional) -gt 0.01) { Write-Host "   FAIL: Wrong additional rent" -ForegroundColor Red; exit 1 }
    Write-Host "   Renewal record OK" -ForegroundColor Green
} else {
    Write-Host "   FAIL: No renewal record" -ForegroundColor Red
    exit 1
}
Write-Host ""

# 8. Verify renewal record in order detail
Write-Host "8. Verify renewal in order detail" -ForegroundColor Yellow
$detailResponseA = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)" -Headers $headers
$detailDataA = $detailResponseA.Content | ConvertFrom-Json
if ($detailDataA.data.renewals -and $detailDataA.data.renewals.Count -eq 1) {
    Write-Host "   Order detail contains renewal record OK" -ForegroundColor Green
} else {
    Write-Host "   FAIL: No renewal in detail" -ForegroundColor Red
    exit 1
}
Write-Host ""

# ==============================================
# Test 2: Conflict Rejection
# ==============================================
Write-Host "=== Test 2: Conflict Rejection ===" -ForegroundColor Cyan
Write-Host ""

# 9. Create order B
Write-Host "9. Create order B (2026-06-16 to 2026-06-18)" -ForegroundColor Yellow
$orderBodyB = @{
    equipment_id = $eq1.id
    start_date = "2026-06-16"
    end_date = "2026-06-18"
    customer_id = 5
    remark = "Test conflict order B"
} | ConvertTo-Json

$orderResponseB = Invoke-WebRequest -Uri "$baseUrl/orders" -Method POST -ContentType "application/json" -Headers $headers -Body $orderBodyB
$orderDataB = $orderResponseB.Content | ConvertFrom-Json
$orderB = $orderDataB.data
Write-Host "   Order B created OK" -ForegroundColor Green
Write-Host ""

# 10. Confirm order B
Write-Host "10. Confirm order B" -ForegroundColor Yellow
$confirmResponseB = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderB.id)/confirm" -Method PUT -Headers $headers
$confirmDataB = $confirmResponseB.Content | ConvertFrom-Json
if ($confirmDataB.data.status -ne "confirmed") { Write-Host "   FAIL" -ForegroundColor Red; exit 1 }
Write-Host "   Confirm OK" -ForegroundColor Green
Write-Host ""

# 11. Try to renew order A to conflict date
Write-Host "11. Try to renew order A to 2026-06-17 (should conflict with B)" -ForegroundColor Yellow
$renewBodyConflict = @{
    new_end_date = "2026-06-17"
    remark = "This should conflict"
} | ConvertTo-Json

try {
    $conflictResponse = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)/renew" -Method PUT -ContentType "application/json" -Headers $headers -Body $renewBodyConflict -ErrorAction Stop
    Write-Host "   FAIL: Should have conflict but succeeded" -ForegroundColor Red
    exit 1
} catch {
    $errorResponse = $_.Exception.Response
    $reader = New-Object System.IO.StreamReader($errorResponse.GetResponseStream())
    $errorContent = $reader.ReadToEnd()
    $errorData = $errorContent | ConvertFrom-Json
    if ($errorData.error -like "*reserved*" -or $errorData.error -like "*conflict*") {
        Write-Host "   Conflict detection OK: $($errorData.error)" -ForegroundColor Green
    } else {
        Write-Host "   FAIL: Wrong error message: $($errorData.error)" -ForegroundColor Red
        exit 1
    }
}
Write-Host ""

# ==============================================
# Test 3: Return and Settlement after Renewal
# ==============================================
Write-Host "=== Test 3: Return and Settlement after Renewal ===" -ForegroundColor Cyan
Write-Host ""

Write-Host "12. Order A status: lent, period: 2026-06-10 to 2026-06-15 (5 days)" -ForegroundColor Green
Write-Host "    Expected return: 2026-06-15 23:59:59" -ForegroundColor Green
Write-Host ""

# 13. Return order A (3 hours late after renewal)
Write-Host "13. Return order A (3 hours late after renewal)" -ForegroundColor Yellow
$returnBodyA = @{
    order_id = $orderA.id
    actual_return_time = "2026-06-16 02:59:59"
    is_damaged = 0
    is_missing = 0
    remark = "3 hours late after renewal"
} | ConvertTo-Json

$returnResponseA = Invoke-WebRequest -Uri "$baseUrl/returns" -Method POST -ContentType "application/json" -Headers $headers -Body $returnBodyA
$returnDataA = $returnResponseA.Content | ConvertFrom-Json
$returnRecordA = $returnDataA.data
Write-Host "   Return completed!" -ForegroundColor Green
Write-Host "   Expected return time: $($returnRecordA.expected_return_time)"
Write-Host "   Late hours: $($returnRecordA.late_hours), late fee: ¥$($returnRecordA.late_fee)"
$expectedLateHours = 3
$expectedLateFee = [math]::Round($expectedLateHours * ($eq1.daily_rent / 24) * 1.5, 2)
if ($returnRecordA.late_hours -ne $expectedLateHours) { 
    Write-Host "   FAIL: Expected $expectedLateHours late hours (based on renewed expected time)" -ForegroundColor Red
    exit 1 
}
Write-Host "   Late hours OK (based on updated expected return time)" -ForegroundColor Green
if ([math]::Abs($returnRecordA.late_fee - $expectedLateFee) -gt 0.01) { Write-Host "   FAIL: Wrong late fee" -ForegroundColor Red; exit 1 }
Write-Host "   Late fee calculation OK" -ForegroundColor Green
Write-Host ""

# 14. Settle order A
Write-Host "14. Settle order A" -ForegroundColor Yellow
$settlementBodyA = @{
    order_id = $orderA.id
    remark = "Settlement after renewal"
} | ConvertTo-Json

$settlementResponseA = Invoke-WebRequest -Uri "$baseUrl/settlements" -Method POST -ContentType "application/json" -Headers $headers -Body $settlementBodyA
$settlementDataA = $settlementResponseA.Content | ConvertFrom-Json
$s = $settlementDataA.data
Write-Host "   Settlement OK!" -ForegroundColor Green
Write-Host "   Total rent: ¥$($s.total_rent), late fee: ¥$($s.late_fee), total: ¥$($s.total_fee)"
Write-Host "   Deposit deducted: ¥$($s.deposit_deducted), refund: ¥$($s.refund_amount), additional: ¥$($s.additional_payment)"
$expectedTotalRent = 5 * $eq1.daily_rent
$expectedTotalFee = $expectedTotalRent + $expectedLateFee
$expectedDeduction = [math]::Min($orderA.deposit, $expectedTotalFee)
$expectedRefund = [math]::Max(0, $orderA.deposit - $expectedDeduction)
$expectedAdditional = [math]::Max(0, $expectedTotalFee - $expectedDeduction)
if ([math]::Abs($s.total_rent - $expectedTotalRent) -gt 0.01) { Write-Host "   FAIL: Wrong total rent (should be 5 days)" -ForegroundColor Red; exit 1 }
Write-Host "   Total rent OK (5 days after renewal)" -ForegroundColor Green
if ([math]::Abs($s.late_fee - $expectedLateFee) -gt 0.01) { Write-Host "   FAIL: Wrong late fee" -ForegroundColor Red; exit 1 }
Write-Host "   Late fee OK (based on renewed expected return time)" -ForegroundColor Green
if ([math]::Abs($s.total_fee - $expectedTotalFee) -gt 0.01) { Write-Host "   FAIL: Wrong total fee" -ForegroundColor Red; exit 1 }
if ([math]::Abs($s.deposit_deducted - $expectedDeduction) -gt 0.01) { Write-Host "   FAIL: Wrong deposit deduction" -ForegroundColor Red; exit 1 }
if ([math]::Abs($s.refund_amount - $expectedRefund) -gt 0.01) { Write-Host "   FAIL: Wrong refund" -ForegroundColor Red; exit 1 }
if ([math]::Abs($s.additional_payment - $expectedAdditional) -gt 0.01) { Write-Host "   FAIL: Wrong additional payment" -ForegroundColor Red; exit 1 }
Write-Host "   All settlement calculations OK" -ForegroundColor Green
Write-Host ""

# 15. Verify final order status
Write-Host "15. Verify final order status" -ForegroundColor Yellow
$finalDetailResponse = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)" -Headers $headers
$finalDetailData = $finalDetailResponse.Content | ConvertFrom-Json
$finalOrder = $finalDetailData.data
Write-Host "   Final status: $($finalOrder.status)"
if ($finalOrder.status -ne "settled") { Write-Host "   FAIL: Expected settled" -ForegroundColor Red; exit 1 }
if ($finalOrder.days -ne 5) { Write-Host "   FAIL: Expected 5 days" -ForegroundColor Red; exit 1 }
if ($finalOrder.renewals -and $finalOrder.renewals.Count -eq 1) {
    Write-Host "   Order contains renewal record OK" -ForegroundColor Green
} else {
    Write-Host "   FAIL: No renewal record in final order" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "ALL TESTS PASSED!" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Test Summary:" -ForegroundColor Yellow
Write-Host "  PASS Test 1: Successful Renewal"
Write-Host "       - Rent calculation correct (2 days -> 5 days)"
Write-Host "       - Period and end date updated correctly"
Write-Host "       - Renewal record created with handler, dates, additional rent"
Write-Host "  PASS Test 2: Conflict Rejection"
Write-Host "       - Conflict with other orders detected correctly"
Write-Host "       - Current order excluded from conflict check"
Write-Host "  PASS Test 3: Return and Settlement after Renewal"
Write-Host "       - Late fee based on updated expected return time"
Write-Host "       - Return check works correctly"
Write-Host "       - Settlement uses renewed total rent (5 days)"
Write-Host "       - All fee calculations correct"
Write-Host ""
Write-Host "Renewal feature fully implemented and tested!" -ForegroundColor Green
Write-Host ""
