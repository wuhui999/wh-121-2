$baseUrl = "http://localhost:3001/api"

Write-Host "=== 摄影棚器材租借系统 - 续租功能测试 ===" -ForegroundColor Cyan
Write-Host ""

$dbPath = "c:\Users\wuhua\Desktop\0602\wh-121-1\wh-121-2\database.sqlite"
if (Test-Path $dbPath) {
    Write-Host "删除现有数据库以确保测试环境干净..." -ForegroundColor Yellow
    Remove-Item $dbPath -Force
    Write-Host "   已删除旧数据库" -ForegroundColor Green
}
Write-Host ""

Write-Host "1. 登录系统 (admin/admin123)" -ForegroundColor Yellow
$loginBody = @{
    username = "admin"
    password = "admin123"
} | ConvertTo-Json

$loginResponse = Invoke-WebRequest -Uri "$baseUrl/auth/login" -Method POST -ContentType "application/json" -Body $loginBody
$loginData = $loginResponse.Content | ConvertFrom-Json
$token = $loginData.data.token
$headers = @{ Authorization = "Bearer $token" }
Write-Host "   登录成功！" -ForegroundColor Green
Write-Host ""

Write-Host "2. 获取器材列表" -ForegroundColor Yellow
$eqResponse = Invoke-WebRequest -Uri "$baseUrl/equipments" -Headers $headers
$eqData = $eqResponse.Content | ConvertFrom-Json
$equipments = $eqData.data
Write-Host "   共 $($equipments.Count) 件器材" -ForegroundColor Green
$eq1 = $equipments[0]
$eq2 = $equipments[1]
Write-Host "   器材1: $($eq1.equipment_no) - $($eq1.brand) $($eq1.model) (¥$($eq1.daily_rent)/天)"
Write-Host "   器材2: $($eq2.equipment_no) - $($eq2.brand) $($eq2.model) (¥$($eq2.daily_rent)/天)"
Write-Host ""

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "测试路径 1: 续租成功" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "3. 创建订单A (器材1，2026-06-10 至 2026-06-12，3天)" -ForegroundColor Yellow
$startDateA = "2026-06-10"
$endDateA = "2026-06-12"
$orderBodyA = @{
    equipment_id = $eq1.id
    start_date = $startDateA
    end_date = $endDateA
    customer_id = 4
    remark = "测试续租订单A"
} | ConvertTo-Json

$orderResponseA = Invoke-WebRequest -Uri "$baseUrl/orders" -Method POST -ContentType "application/json" -Headers $headers -Body $orderBodyA
$orderDataA = $orderResponseA.Content | ConvertFrom-Json
$orderA = $orderDataA.data
Write-Host "   订单A创建成功！" -ForegroundColor Green
Write-Host "   订单号: $($orderA.order_no), ID: $($orderA.id)"
Write-Host "   租期: $startDateA 至 $endDateA ($($orderA.days)天)"
Write-Host "   租金: ¥$($orderA.total_rent) (3 × ¥$($eq1.daily_rent))"
$expectedRentA = 3 * $eq1.daily_rent
if ([math]::Abs($orderA.total_rent - $expectedRentA) -lt 0.01) {
    Write-Host "   租金计算正确 ✅" -ForegroundColor Green
} else {
    Write-Host "   租金计算错误 ❌ (预期: ¥$expectedRentA)" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "4. 确认订单A" -ForegroundColor Yellow
$confirmResponseA = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)/confirm" -Method PUT -Headers $headers
$confirmDataA = $confirmResponseA.Content | ConvertFrom-Json
Write-Host "   订单A确认成功！状态: $($confirmDataA.data.status)" -ForegroundColor Green
Write-Host ""

Write-Host "5. 出借订单A" -ForegroundColor Yellow
$lendingBodyA = @{
    order_id = $orderA.id
    appearance = "外观完好"
    accessories = "配件齐全"
    deposit_received = $orderA.deposit
    handler_id = 1
    remark = "正常出借"
} | ConvertTo-Json

$lendingResponseA = Invoke-WebRequest -Uri "$baseUrl/lendings" -Method POST -ContentType "application/json" -Headers $headers -Body $lendingBodyA
$lendingDataA = $lendingResponseA.Content | ConvertFrom-Json
Write-Host "   订单A出借成功！状态: lent" -ForegroundColor Green
Write-Host ""

Write-Host "6. 续租订单A (延长至 2026-06-15，共6天)" -ForegroundColor Yellow
$newEndDateA = "2026-06-15"
$renewBodyA = @{
    new_end_date = $newEndDateA
    remark = "客户需要多租3天"
} | ConvertTo-Json

$renewResponseA = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)/renew" -Method PUT -ContentType "application/json" -Headers $headers -Body $renewBodyA
$renewDataA = $renewResponseA.Content | ConvertFrom-Json
Write-Host "   续租成功！" -ForegroundColor Green
Write-Host "   新租期: 6天 (原3天 + 延长3天)"
Write-Host "   新结束日期: $newEndDateA"
$expectedAdditionalRent = 3 * $eq1.daily_rent
$expectedNewTotalRent = 6 * $eq1.daily_rent
if ([math]::Abs($renewDataA.data.additional_rent - $expectedAdditionalRent) -lt 0.01) {
    Write-Host "   追加租金: ¥$($renewDataA.data.additional_rent) ✅" -ForegroundColor Green
} else {
    Write-Host "   追加租金错误 ❌ (预期: ¥$expectedAdditionalRent, 实际: ¥$($renewDataA.data.additional_rent))" -ForegroundColor Red
    exit 1
}
if ([math]::Abs($renewDataA.data.order.total_rent - $expectedNewTotalRent) -lt 0.01) {
    Write-Host "   新总租金: ¥$($renewDataA.data.order.total_rent) ✅" -ForegroundColor Green
} else {
    Write-Host "   新总租金错误 ❌ (预期: ¥$expectedNewTotalRent, 实际: ¥$($renewDataA.data.order.total_rent))" -ForegroundColor Red
    exit 1
}
if ($renewDataA.data.order.days -eq 6) {
    Write-Host "   新租期天数: $($renewDataA.data.order.days)天 ✅" -ForegroundColor Green
} else {
    Write-Host "   新租期天数错误 ❌ (预期: 6天, 实际: $($renewDataA.data.order.days)天)" -ForegroundColor Red
    exit 1
}
if ($renewDataA.data.order.end_date -eq $newEndDateA) {
    Write-Host "   新结束日期: $($renewDataA.data.order.end_date) ✅" -ForegroundColor Green
} else {
    Write-Host "   新结束日期错误 ❌ (预期: $newEndDateA, 实际: $($renewDataA.data.order.end_date))" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "7. 验证续租记录" -ForegroundColor Yellow
if ($renewDataA.data.renewals -and $renewDataA.data.renewals.Count -eq 1) {
    $renewal = $renewDataA.data.renewals[0]
    Write-Host "   续租记录存在 ✅" -ForegroundColor Green
    if ($renewal.old_days -eq 3 -and $renewal.new_days -eq 6) {
        Write-Host "   租期变更: 3天 → 6天 ✅" -ForegroundColor Green
    } else {
        Write-Host "   租期变更错误 ❌" -ForegroundColor Red
        exit 1
    }
    if ([math]::Abs($renewal.additional_rent - $expectedAdditionalRent) -lt 0.01) {
        Write-Host "   追加租金记录: ¥$($renewal.additional_rent) ✅" -ForegroundColor Green
    } else {
        Write-Host "   追加租金记录错误 ❌" -ForegroundColor Red
        exit 1
    }
    if ($renewal.old_end_date -eq $endDateA -and $renewal.new_end_date -eq $newEndDateA) {
        Write-Host "   日期变更: $endDateA → $newEndDateA ✅" -ForegroundColor Green
    } else {
        Write-Host "   日期变更错误 ❌" -ForegroundColor Red
        exit 1
    }
    Write-Host "   操作人: $($renewal.handler_name)"
} else {
    Write-Host "   续租记录不存在或数量错误 ❌" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "8. 验证订单详情中的续租记录" -ForegroundColor Yellow
$detailResponseA = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)" -Headers $headers
$detailDataA = $detailResponseA.Content | ConvertFrom-Json
if ($detailDataA.data.renewals -and $detailDataA.data.renewals.Count -eq 1) {
    Write-Host "   订单详情包含续租记录 ✅" -ForegroundColor Green
} else {
    Write-Host "   订单详情缺少续租记录 ❌" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "测试路径 2: 冲突拒绝" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "9. 创建订单B (器材1，2026-06-16 至 2026-06-18)" -ForegroundColor Yellow
$startDateB = "2026-06-16"
$endDateB = "2026-06-18"
$orderBodyB = @{
    equipment_id = $eq1.id
    start_date = $startDateB
    end_date = $endDateB
    customer_id = 5
    remark = "测试冲突订单B"
} | ConvertTo-Json

$orderResponseB = Invoke-WebRequest -Uri "$baseUrl/orders" -Method POST -ContentType "application/json" -Headers $headers -Body $orderBodyB
$orderDataB = $orderResponseB.Content | ConvertFrom-Json
$orderB = $orderDataB.data
Write-Host "   订单B创建成功！" -ForegroundColor Green
Write-Host "   租期: $startDateB 至 $endDateB"
Write-Host ""

Write-Host "10. 确认订单B" -ForegroundColor Yellow
$confirmResponseB = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderB.id)/confirm" -Method PUT -Headers $headers
$confirmDataB = $confirmResponseB.Content | ConvertFrom-Json
Write-Host "   订单B确认成功！" -ForegroundColor Green
Write-Host ""

Write-Host "11. 尝试续租订单A至 2026-06-17 (与订单B冲突)" -ForegroundColor Yellow
$conflictEndDate = "2026-06-17"
$renewBodyConflict = @{
    new_end_date = $conflictEndDate
    remark = "这个续租应该冲突"
} | ConvertTo-Json

try {
    $conflictResponse = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)/renew" -Method PUT -ContentType "application/json" -Headers $headers -Body $renewBodyConflict -ErrorAction Stop
    Write-Host "   错误: 应该检测到冲突但成功了！❌" -ForegroundColor Red
    exit 1
} catch {
    $errorResponse = $_.Exception.Response
    $reader = New-Object System.IO.StreamReader($errorResponse.GetResponseStream())
    $errorContent = $reader.ReadToEnd()
    $errorData = $errorContent | ConvertFrom-Json
    if ($errorData.error -like "*已被预约*" -or $errorData.error -like "*冲突*") {
        Write-Host "   冲突检测成功！✅" -ForegroundColor Green
        Write-Host "   错误信息: $($errorData.error)"
    } else {
        Write-Host "   冲突检测失败，错误信息不正确 ❌" -ForegroundColor Red
        Write-Host "   实际错误: $($errorData.error)"
        exit 1
    }
}
Write-Host ""

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "测试路径 3: 续租后归还结算" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "12. 续租订单A至 2026-06-15 (不冲突，已成功过，现在验证归还)" -ForegroundColor Green
Write-Host "    订单A当前状态: lent (已出借)"
Write-Host "    订单A当前租期: 2026-06-10 至 2026-06-15 (6天)"
Write-Host "    订单A预计归还时间: 2026-06-15 23:59:59"
Write-Host ""

Write-Host "13. 归还订单A (续租后迟还3小时，无损坏)" -ForegroundColor Yellow
$actualReturnTime = "2026-06-16 02:59:59"
$returnBodyA = @{
    order_id = $orderA.id
    actual_return_time = $actualReturnTime
    is_damaged = 0
    is_missing = 0
    remark = "续租后迟还3小时"
} | ConvertTo-Json

$returnResponseA = Invoke-WebRequest -Uri "$baseUrl/returns" -Method POST -ContentType "application/json" -Headers $headers -Body $returnBodyA
$returnDataA = $returnResponseA.Content | ConvertFrom-Json
$returnRecordA = $returnDataA.data
Write-Host "   归还检查完成！" -ForegroundColor Green
Write-Host "   实际归还时间: $actualReturnTime"
Write-Host "   预计归还时间: $($returnRecordA.expected_return_time)"
$expectedLateHours = 3
$expectedLateFee = [math]::Round($expectedLateHours * ($eq1.daily_rent / 24) * 1.5, 2)
Write-Host "   迟还: $($returnRecordA.late_hours) 小时"
Write-Host "   迟还费: ¥$($returnRecordA.late_fee)"
if ($returnRecordA.late_hours -eq $expectedLateHours) {
    Write-Host "   迟还小时数正确 (以更新后的预计归还时间计算) ✅" -ForegroundColor Green
} else {
    Write-Host "   迟还小时数错误 ❌ (预期: $expectedLateHours, 实际: $($returnRecordA.late_hours))" -ForegroundColor Red
    Write-Host "   注意: 超时费以更新后的预计归还时间为准"
    exit 1
}
if ([math]::Abs($returnRecordA.late_fee - $expectedLateFee) -lt 0.01) {
    Write-Host "   迟还费计算正确 ✅" -ForegroundColor Green
} else {
    Write-Host "   迟还费计算错误 ❌ (预期: ¥$expectedLateFee, 实际: ¥$($returnRecordA.late_fee))" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "14. 结算订单A (续租后)" -ForegroundColor Yellow
$settlementBodyA = @{
    order_id = $orderA.id
    remark = "续租后结算"
} | ConvertTo-Json

$settlementResponseA = Invoke-WebRequest -Uri "$baseUrl/settlements" -Method POST -ContentType "application/json" -Headers $headers -Body $settlementBodyA
$settlementDataA = $settlementResponseA.Content | ConvertFrom-Json
$s = $settlementDataA.data
Write-Host "   结算成功！" -ForegroundColor Green
Write-Host "   总租金: ¥$($s.total_rent)"
Write-Host "   迟还费: ¥$($s.late_fee)"
Write-Host "   总费用: ¥$($s.total_fee)"
Write-Host "   押金抵扣: ¥$($s.deposit_deducted)"
Write-Host "   应退金额: ¥$($s.refund_amount)"
Write-Host "   需补付: ¥$($s.additional_payment)"

$expectedTotalRent = 6 * $eq1.daily_rent
$expectedTotalFee = $expectedTotalRent + $expectedLateFee
$expectedDeduction = [math]::Min($orderA.deposit, $expectedTotalFee)
$expectedRefund = [math]::Max(0, $orderA.deposit - $expectedDeduction)
$expectedAdditional = [math]::Max(0, $expectedTotalFee - $expectedDeduction)

if ([math]::Abs($s.total_rent - $expectedTotalRent) -lt 0.01) {
    Write-Host "   总租金正确 (按续租后6天计算) ✅" -ForegroundColor Green
} else {
    Write-Host "   总租金错误 ❌ (预期: ¥$expectedTotalRent, 实际: ¥$($s.total_rent))" -ForegroundColor Red
    exit 1
}
if ([math]::Abs($s.late_fee - $expectedLateFee) -lt 0.01) {
    Write-Host "   迟还费正确 (按续租后预计归还时间计算) ✅" -ForegroundColor Green
} else {
    Write-Host "   迟还费错误 ❌ (预期: ¥$expectedLateFee, 实际: ¥$($s.late_fee))" -ForegroundColor Red
    exit 1
}
if ([math]::Abs($s.total_fee - $expectedTotalFee) -lt 0.01) {
    Write-Host "   总费用正确 ✅" -ForegroundColor Green
} else {
    Write-Host "   总费用错误 ❌ (预期: ¥$expectedTotalFee, 实际: ¥$($s.total_fee))" -ForegroundColor Red
    exit 1
}
if ([math]::Abs($s.deposit_deducted - $expectedDeduction) -lt 0.01) {
    Write-Host "   押金抵扣正确 ✅" -ForegroundColor Green
} else {
    Write-Host "   押金抵扣错误 ❌ (预期: ¥$expectedDeduction, 实际: ¥$($s.deposit_deducted))" -ForegroundColor Red
    exit 1
}
if ([math]::Abs($s.refund_amount - $expectedRefund) -lt 0.01) {
    Write-Host "   应退金额正确 ✅" -ForegroundColor Green
} else {
    Write-Host "   应退金额错误 ❌ (预期: ¥$expectedRefund, 实际: ¥$($s.refund_amount))" -ForegroundColor Red
    exit 1
}
if ([math]::Abs($s.additional_payment - $expectedAdditional) -lt 0.01) {
    Write-Host "   需补付金额正确 ✅" -ForegroundColor Green
} else {
    Write-Host "   需补付金额错误 ❌ (预期: ¥$expectedAdditional, 实际: ¥$($s.additional_payment))" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "15. 验证订单状态流转" -ForegroundColor Yellow
$finalDetailResponse = Invoke-WebRequest -Uri "$baseUrl/orders/$($orderA.id)" -Headers $headers
$finalDetailData = $finalDetailResponse.Content | ConvertFrom-Json
$finalOrder = $finalDetailData.data
Write-Host "   订单A最终状态: $($finalOrder.status)"
if ($finalOrder.status -eq "settled") {
    Write-Host "   订单状态正确 (settled) ✅" -ForegroundColor Green
} else {
    Write-Host "   订单状态错误 ❌ (预期: settled, 实际: $($finalOrder.status))" -ForegroundColor Red
    exit 1
}
if ($finalOrder.days -eq 6) {
    Write-Host "   订单最终租期: 6天 ✅" -ForegroundColor Green
} else {
    Write-Host "   订单最终租期错误 ❌ (预期: 6天, 实际: $($finalOrder.days)天)" -ForegroundColor Red
    exit 1
}
if ($finalOrder.renewals -and $finalOrder.renewals.Count -eq 1) {
    Write-Host "   订单包含续租记录 ✅" -ForegroundColor Green
} else {
    Write-Host "   订单缺少续租记录 ❌" -ForegroundColor Red
    exit 1
}
Write-Host ""

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "所有测试通过！🎉" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "测试结果汇总:" -ForegroundColor Yellow
Write-Host "  ✅ 测试路径 1: 续租成功"
Write-Host "     - 租金计算正确"
Write-Host "     - 租期、结束日期更新正确"
Write-Host "     - 续租记录创建正确"
Write-Host "     - 续租记录包含操作人、前后时间、追加租金"
Write-Host "  ✅ 测试路径 2: 冲突拒绝"
Write-Host "     - 与其他订单冲突时正确拒绝"
Write-Host "     - 排除当前订单进行冲突检测"
Write-Host "  ✅ 测试路径 3: 续租后归还结算"
Write-Host "     - 超时费以更新后的预计归还时间计算"
Write-Host "     - 归还检查正常"
Write-Host "     - 结算按续租后总租金计算"
Write-Host "     - 所有费用计算正确"
Write-Host ""
Write-Host "续租功能完整实现并通过所有测试！✅" -ForegroundColor Green
Write-Host ""
