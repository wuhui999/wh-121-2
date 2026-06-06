import fetch from 'node-fetch';

const baseUrl = 'http://localhost:3001/api';

let token = '';
let headers = {};

async function login() {
  console.log('\n\x1b[33m1. 登录系统 (admin/admin123)\x1b[0m');
  const response = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'admin', password: 'admin123' })
  });
  const data = await response.json();
  token = data.data.token;
  headers = { 'Authorization': `Bearer ${token}`, 'Content-Type': 'application/json' };
  console.log('   \x1b[32m登录成功！\x1b[0m');
}

async function getEquipments() {
  console.log('\n\x1b[33m2. 获取器材列表\x1b[0m');
  const response = await fetch(`${baseUrl}/equipments`, { headers });
  const data = await response.json();
  const equipments = data.data;
  console.log(`   \x1b[32m共 ${equipments.length} 件器材\x1b[0m`);
  console.log(`   器材1: ${equipments[0].equipment_no} - ${equipments[0].brand} ${equipments[0].model} (¥${equipments[0].daily_rent}/天)`);
  console.log(`   器材2: ${equipments[1].equipment_no} - ${equipments[1].brand} ${equipments[1].model} (¥${equipments[1].daily_rent}/天)`);
  return equipments;
}

function assert(condition, message) {
  if (!condition) {
    console.log(`   \x1b[31m❌ ${message}\x1b[0m`);
    process.exit(1);
  }
  console.log(`   \x1b[32m✅ ${message}\x1b[0m`);
}

async function runTests() {
  console.log('\x1b[36m=== 摄影棚器材租借系统 - 续租功能测试 ===\x1b[0m');

  await login();
  const equipments = await getEquipments();
  const eq1 = equipments[0];
  const eq2 = equipments[1];

  console.log('\n\x1b[36m==============================================\x1b[0m');
  console.log('\x1b[36m测试路径 1: 续租成功\x1b[0m');
  console.log('\x1b[36m==============================================\x1b[0m');

  console.log('\n\x1b[33m3. 创建订单A (器材1，2026-06-10 至 2026-06-12，3天)\x1b[0m');
  const startDateA = '2026-06-10';
  const endDateA = '2026-06-12';
  const orderResponseA = await fetch(`${baseUrl}/orders`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      equipment_id: eq1.id,
      start_date: startDateA,
      end_date: endDateA,
      customer_id: 4,
      remark: '测试续租订单A'
    })
  });
  const orderDataA = await orderResponseA.json();
  const orderA = orderDataA.data;
  console.log(`   \x1b[32m订单A创建成功！\x1b[0m`);
  console.log(`   订单号: ${orderA.order_no}, ID: ${orderA.id}`);
  console.log(`   租期: ${startDateA} 至 ${endDateA} (${orderA.days}天)`);
  console.log(`   租金: ¥${orderA.total_rent} (3 × ¥${eq1.daily_rent})`);
  const expectedRentA = 3 * eq1.daily_rent;
  assert(Math.abs(orderA.total_rent - expectedRentA) < 0.01, `租金计算正确 (¥${orderA.total_rent})`);

  console.log('\n\x1b[33m4. 确认订单A\x1b[0m');
  const confirmResponseA = await fetch(`${baseUrl}/orders/${orderA.id}/confirm`, { method: 'PUT', headers });
  const confirmDataA = await confirmResponseA.json();
  assert(confirmDataA.data.status === 'confirmed', `订单确认成功，状态: ${confirmDataA.data.status}`);

  console.log('\n\x1b[33m5. 出借订单A\x1b[0m');
  const lendingResponseA = await fetch(`${baseUrl}/lendings`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      order_id: orderA.id,
      appearance: '外观完好',
      accessories: '配件齐全',
      deposit_received: orderA.deposit,
      handler_id: 1,
      remark: '正常出借'
    })
  });
  const lendingDataA = await lendingResponseA.json();
  assert(lendingDataA.success, '订单出借成功');

  console.log('\n\x1b[33m6. 续租订单A (延长至 2026-06-15，共6天)\x1b[0m');
  const newEndDateA = '2026-06-15';
  const renewResponseA = await fetch(`${baseUrl}/orders/${orderA.id}/renew`, {
    method: 'PUT',
    headers,
    body: JSON.stringify({
      new_end_date: newEndDateA,
      remark: '客户需要多租3天'
    })
  });
  const renewDataA = await renewResponseA.json();
  console.log(`   \x1b[32m续租成功！\x1b[0m`);
  console.log(`   新租期: 6天 (原3天 + 延长3天)`);
  console.log(`   新结束日期: ${newEndDateA}`);
  const expectedAdditionalRent = 3 * eq1.daily_rent;
  const expectedNewTotalRent = 6 * eq1.daily_rent;
  assert(Math.abs(renewDataA.data.additional_rent - expectedAdditionalRent) < 0.01, `追加租金: ¥${renewDataA.data.additional_rent}`);
  assert(Math.abs(renewDataA.data.order.total_rent - expectedNewTotalRent) < 0.01, `新总租金: ¥${renewDataA.data.order.total_rent}`);
  assert(renewDataA.data.order.days === 6, `新租期天数: ${renewDataA.data.order.days}天`);
  assert(renewDataA.data.order.end_date === newEndDateA, `新结束日期: ${renewDataA.data.order.end_date}`);

  console.log('\n\x1b[33m7. 验证续租记录\x1b[0m');
  assert(renewDataA.data.renewals && renewDataA.data.renewals.length === 1, '续租记录存在');
  const renewal = renewDataA.data.renewals[0];
  assert(renewal.old_days === 3 && renewal.new_days === 6, `租期变更: 3天 → 6天`);
  assert(Math.abs(renewal.additional_rent - expectedAdditionalRent) < 0.01, `追加租金记录: ¥${renewal.additional_rent}`);
  assert(renewal.old_end_date === endDateA && renewal.new_end_date === newEndDateA, `日期变更: ${endDateA} → ${newEndDateA}`);
  console.log(`   操作人: ${renewal.handler_name}`);

  console.log('\n\x1b[33m8. 验证订单详情中的续租记录\x1b[0m');
  const detailResponseA = await fetch(`${baseUrl}/orders/${orderA.id}`, { headers });
  const detailDataA = await detailResponseA.json();
  assert(detailDataA.data.renewals && detailDataA.data.renewals.length === 1, '订单详情包含续租记录');

  console.log('\n\x1b[36m==============================================\x1b[0m');
  console.log('\x1b[36m测试路径 2: 冲突拒绝\x1b[0m');
  console.log('\x1b[36m==============================================\x1b[0m');

  console.log('\n\x1b[33m9. 创建订单B (器材1，2026-06-16 至 2026-06-18)\x1b[0m');
  const startDateB = '2026-06-16';
  const endDateB = '2026-06-18';
  const orderResponseB = await fetch(`${baseUrl}/orders`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      equipment_id: eq1.id,
      start_date: startDateB,
      end_date: endDateB,
      customer_id: 5,
      remark: '测试冲突订单B'
    })
  });
  const orderDataB = await orderResponseB.json();
  const orderB = orderDataB.data;
  console.log(`   \x1b[32m订单B创建成功！\x1b[0m`);
  console.log(`   租期: ${startDateB} 至 ${endDateB}`);

  console.log('\n\x1b[33m10. 确认订单B\x1b[0m');
  const confirmResponseB = await fetch(`${baseUrl}/orders/${orderB.id}/confirm`, { method: 'PUT', headers });
  const confirmDataB = await confirmResponseB.json();
  assert(confirmDataB.data.status === 'confirmed', '订单B确认成功');

  console.log('\n\x1b[33m11. 尝试续租订单A至 2026-06-17 (与订单B冲突)\x1b[0m');
  const conflictEndDate = '2026-06-17';
  const conflictResponse = await fetch(`${baseUrl}/orders/${orderA.id}/renew`, {
    method: 'PUT',
    headers,
    body: JSON.stringify({
      new_end_date: conflictEndDate,
      remark: '这个续租应该冲突'
    })
  });
  const conflictData = await conflictResponse.json();
  assert(!conflictData.success && (conflictData.error.includes('已被预约') || conflictData.error.includes('冲突')), `冲突检测成功: ${conflictData.error}`);

  console.log('\n\x1b[36m==============================================\x1b[0m');
  console.log('\x1b[36m测试路径 3: 续租后归还结算\x1b[0m');
  console.log('\x1b[36m==============================================\x1b[0m');

  console.log('\n\x1b[32m12. 订单A当前状态: lent (已出借)\x1b[0m');
  console.log('    订单A当前租期: 2026-06-10 至 2026-06-15 (6天)');
  console.log('    订单A预计归还时间: 2026-06-15 23:59:59');

  console.log('\n\x1b[33m13. 归还订单A (续租后迟还3小时，无损坏)\x1b[0m');
  const actualReturnTime = '2026-06-16 02:59:59';
  const returnResponseA = await fetch(`${baseUrl}/returns`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      order_id: orderA.id,
      actual_return_time: actualReturnTime,
      is_damaged: 0,
      is_missing: 0,
      remark: '续租后迟还3小时'
    })
  });
  const returnDataA = await returnResponseA.json();
  const returnRecordA = returnDataA.data;
  console.log(`   \x1b[32m归还检查完成！\x1b[0m`);
  console.log(`   实际归还时间: ${actualReturnTime}`);
  console.log(`   预计归还时间: ${returnRecordA.expected_return_time}`);
  const expectedLateHours = 3;
  const expectedLateFee = Number((expectedLateHours * (eq1.daily_rent / 24) * 1.5).toFixed(2));
  console.log(`   迟还: ${returnRecordA.late_hours} 小时`);
  console.log(`   迟还费: ¥${returnRecordA.late_fee}`);
  assert(returnRecordA.late_hours === expectedLateHours, `迟还小时数正确 (以更新后的预计归还时间计算): ${returnRecordA.late_hours}小时`);
  assert(Math.abs(returnRecordA.late_fee - expectedLateFee) < 0.01, `迟还费计算正确: ¥${returnRecordA.late_fee}`);

  console.log('\n\x1b[33m14. 结算订单A (续租后)\x1b[0m');
  const settlementResponseA = await fetch(`${baseUrl}/settlements`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      order_id: orderA.id,
      remark: '续租后结算'
    })
  });
  const settlementDataA = await settlementResponseA.json();
  const s = settlementDataA.data;
  console.log(`   \x1b[32m结算成功！\x1b[0m`);
  console.log(`   总租金: ¥${s.total_rent}`);
  console.log(`   迟还费: ¥${s.late_fee}`);
  console.log(`   总费用: ¥${s.total_fee}`);
  console.log(`   押金抵扣: ¥${s.deposit_deducted}`);
  console.log(`   应退金额: ¥${s.refund_amount}`);
  console.log(`   需补付: ¥${s.additional_payment}`);

  const expectedTotalRent = 6 * eq1.daily_rent;
  const expectedTotalFee = expectedTotalRent + expectedLateFee;
  const expectedDeduction = Math.min(orderA.deposit, expectedTotalFee);
  const expectedRefund = Math.max(0, orderA.deposit - expectedDeduction);
  const expectedAdditional = Math.max(0, expectedTotalFee - expectedDeduction);

  assert(Math.abs(s.total_rent - expectedTotalRent) < 0.01, `总租金正确 (按续租后6天计算): ¥${s.total_rent}`);
  assert(Math.abs(s.late_fee - expectedLateFee) < 0.01, `迟还费正确 (按续租后预计归还时间计算): ¥${s.late_fee}`);
  assert(Math.abs(s.total_fee - expectedTotalFee) < 0.01, `总费用正确: ¥${s.total_fee}`);
  assert(Math.abs(s.deposit_deducted - expectedDeduction) < 0.01, `押金抵扣正确: ¥${s.deposit_deducted}`);
  assert(Math.abs(s.refund_amount - expectedRefund) < 0.01, `应退金额正确: ¥${s.refund_amount}`);
  assert(Math.abs(s.additional_payment - expectedAdditional) < 0.01, `需补付金额正确: ¥${s.additional_payment}`);

  console.log('\n\x1b[33m15. 验证订单状态流转\x1b[0m');
  const finalDetailResponse = await fetch(`${baseUrl}/orders/${orderA.id}`, { headers });
  const finalDetailData = await finalDetailResponse.json();
  const finalOrder = finalDetailData.data;
  console.log(`   订单A最终状态: ${finalOrder.status}`);
  assert(finalOrder.status === 'settled', `订单状态正确 (settled)`);
  assert(finalOrder.days === 6, `订单最终租期: ${finalOrder.days}天`);
  assert(finalOrder.renewals && finalOrder.renewals.length === 1, '订单包含续租记录');

  console.log('\n\x1b[36m==============================================\x1b[0m');
  console.log('\x1b[32m所有测试通过！🎉\x1b[0m');
  console.log('\x1b[36m==============================================\x1b[0m');
  console.log('\n\x1b[33m测试结果汇总:\x1b[0m');
  console.log('  ✅ 测试路径 1: 续租成功');
  console.log('     - 租金计算正确');
  console.log('     - 租期、结束日期更新正确');
  console.log('     - 续租记录创建正确');
  console.log('     - 续租记录包含操作人、前后时间、追加租金');
  console.log('  ✅ 测试路径 2: 冲突拒绝');
  console.log('     - 与其他订单冲突时正确拒绝');
  console.log('     - 排除当前订单进行冲突检测');
  console.log('  ✅ 测试路径 3: 续租后归还结算');
  console.log('     - 超时费以更新后的预计归还时间计算');
  console.log('     - 归还检查正常');
  console.log('     - 结算按续租后总租金计算');
  console.log('     - 所有费用计算正确');
  console.log('\n\x1b[32m续租功能完整实现并通过所有测试！✅\x1b[0m');
  console.log('');
}

runTests().catch(err => {
  console.error('\x1b[31m测试失败:\x1b[0m', err);
  process.exit(1);
});
