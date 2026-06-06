const baseUrl = 'http://localhost:3001/api';

const log = (msg, color = 'white') => {
  const colors = {
    red: '\x1b[31m',
    green: '\x1b[32m',
    yellow: '\x1b[33m',
    blue: '\x1b[34m',
    cyan: '\x1b[36m',
    white: '\x1b[37m',
  };
  console.log(colors[color] + msg + '\x1b[0m');
};

const assert = (condition, msg) => {
  if (!condition) {
    log('  FAIL: ' + msg, 'red');
    process.exit(1);
  }
  log('  OK: ' + msg, 'green');
};

async function runTests() {
  log('=== Renewal Feature Test ===', 'cyan');
  log('');

  // 1. Login
  log('1. Login (admin/admin123)', 'yellow');
  const loginRes = await fetch(baseUrl + '/auth/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'admin', password: 'admin123' }),
  });
  const loginData = await loginRes.json();
  const token = loginData.data.token;
  const headers = {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ' + token,
  };
  log('  Login OK', 'green');
  log('');

  // 2. Get equipments
  log('2. Get equipments', 'yellow');
  const eqRes = await fetch(baseUrl + '/equipments', { headers });
  const eqData = await eqRes.json();
  const eq1 = eqData.data[0];
  log(`  Equipment: ${eq1.equipment_no}, daily rent: ¥${eq1.daily_rent}`, 'green');
  log('');

  // ==============================================
  // Test 1: Successful Renewal
  // ==============================================
  log('=== Test 1: Successful Renewal ===', 'cyan');
  log('');

  // 3. Create order A
  log('3. Create order A (2026-07-10 to 2026-07-12, 2 days)', 'yellow');
  const orderARes = await fetch(baseUrl + '/orders', {
    method: 'POST',
    headers,
    body: JSON.stringify({
      equipment_id: eq1.id,
      start_date: '2026-07-10',
      end_date: '2026-07-12',
      customer_id: 4,
      remark: 'Test renewal order A',
    }),
  });
  const orderAData = await orderARes.json();
  const orderA = orderAData.data;
  log(`  Order A created, rent: ¥${orderA.total_rent}, days: ${orderA.days}`, 'green');
  assert(orderA.days === 2, 'Expected 2 days');
  const expectedRent = 2 * eq1.daily_rent;
  assert(Math.abs(orderA.total_rent - expectedRent) < 0.01, 'Rent calculation correct');
  log('');

  // 4. Confirm order A
  log('4. Confirm order A', 'yellow');
  const confirmARes = await fetch(baseUrl + '/orders/' + orderA.id + '/confirm', {
    method: 'PUT',
    headers,
  });
  const confirmAData = await confirmARes.json();
  assert(confirmAData.data.status === 'confirmed', 'Order confirmed');
  log('');

  // 5. Lend order A
  log('5. Lend order A', 'yellow');
  const lendingARes = await fetch(baseUrl + '/lendings', {
    method: 'POST',
    headers,
    body: JSON.stringify({
      order_id: orderA.id,
      appearance: 'Good condition',
      accessories: '["Battery x1", "Charger x1", "Strap x1"]',
      deposit_received: orderA.deposit,
      handler_id: 1,
      remark: 'Normal lending',
    }),
  });
  const lendingAData = await lendingARes.json();
  assert(lendingAData.success === true, 'Lending successful');
  log('');

  // 6. Renew order A
  log('6. Renew order A (extend to 2026-07-15, total 5 days)', 'yellow');
  const renewARes = await fetch(baseUrl + '/orders/' + orderA.id + '/renew', {
    method: 'PUT',
    headers,
    body: JSON.stringify({
      new_end_date: '2026-07-15',
      remark: 'Customer needs 3 more days',
    }),
  });
  const renewAData = await renewARes.json();
  assert(renewAData.success === true, 'Renewal successful');
  const renewedOrder = renewAData.data.order;
  const additionalRent = renewAData.data.additional_rent;
  log(`  New days: ${renewedOrder.days}, new rent: ¥${renewedOrder.total_rent}`, 'green');
  log(`  Additional rent: ¥${additionalRent}`, 'green');
  assert(renewedOrder.days === 5, 'Expected 5 days after renewal');
  assert(renewedOrder.end_date === '2026-07-15', 'End date updated correctly');
  const expectedNewRent = 5 * eq1.daily_rent;
  assert(Math.abs(renewedOrder.total_rent - expectedNewRent) < 0.01, 'New total rent correct');
  const expectedAdditional = 3 * eq1.daily_rent;
  assert(Math.abs(additionalRent - expectedAdditional) < 0.01, 'Additional rent correct');
  log('');

  // 7. Verify renewal record
  log('7. Verify renewal record', 'yellow');
  const renewals = renewAData.data.renewals;
  assert(renewals && renewals.length === 1, 'Renewal record exists');
  const renewal = renewals[0];
  log(`  Old days: ${renewal.old_days} -> New days: ${renewal.new_days}`, 'green');
  log(`  Old end: ${renewal.old_end_date} -> New end: ${renewal.new_end_date}`, 'green');
  log(`  Handler: ${renewal.handler_name}`, 'green');
  assert(renewal.old_days === 2 && renewal.new_days === 5, 'Days change correct');
  assert(renewal.old_end_date === '2026-07-12' && renewal.new_end_date === '2026-07-15', 'Dates change correct');
  assert(Math.abs(renewal.additional_rent - expectedAdditional) < 0.01, 'Additional rent in record correct');
  log('');

  // 8. Verify renewal record in order detail
  log('8. Verify renewal in order detail', 'yellow');
  const detailARes = await fetch(baseUrl + '/orders/' + orderA.id, { headers });
  const detailAData = await detailARes.json();
  assert(detailAData.data.renewals && detailAData.data.renewals.length === 1, 'Order detail contains renewal record');
  log('');

  // ==============================================
  // Test 2: Conflict Rejection
  // ==============================================
  log('=== Test 2: Conflict Rejection ===', 'cyan');
  log('');

  // 9. Create order B
  log('9. Create order B (2026-07-16 to 2026-07-18)', 'yellow');
  const orderBRes = await fetch(baseUrl + '/orders', {
    method: 'POST',
    headers,
    body: JSON.stringify({
      equipment_id: eq1.id,
      start_date: '2026-07-16',
      end_date: '2026-07-18',
      customer_id: 5,
      remark: 'Test conflict order B',
    }),
  });
  const orderBData = await orderBRes.json();
  const orderB = orderBData.data;
  log('  Order B created OK', 'green');
  log('');

  // 10. Confirm order B
  log('10. Confirm order B', 'yellow');
  const confirmBRes = await fetch(baseUrl + '/orders/' + orderB.id + '/confirm', {
    method: 'PUT',
    headers,
  });
  const confirmBData = await confirmBRes.json();
  assert(confirmBData.data.status === 'confirmed', 'Order B confirmed');
  log('');

  // 11. Try to renew order A to conflict date
  log('11. Try to renew order A to 2026-07-17 (should conflict with B)', 'yellow');
  const conflictRes = await fetch(baseUrl + '/orders/' + orderA.id + '/renew', {
    method: 'PUT',
    headers,
    body: JSON.stringify({
      new_end_date: '2026-07-17',
      remark: 'This should conflict',
    }),
  });
  const conflictData = await conflictRes.json();
  assert(conflictRes.status === 400, 'Request rejected with 400');
  assert(conflictData.error && (conflictData.error.includes('已被预约') || conflictData.error.includes('conflict')), 'Conflict detected correctly');
  log(`  Conflict detection OK: ${conflictData.error}`, 'green');
  log('');

  // ==============================================
  // Test 3: Return and Settlement after Renewal
  // ==============================================
  log('=== Test 3: Return and Settlement after Renewal ===', 'cyan');
  log('');

  log('12. Order A status: lent, period: 2026-07-10 to 2026-07-15 (5 days)', 'green');
  log('    Expected return: 2026-07-15 23:59:59', 'green');
  log('');

  // 13. Return order A (3 hours late after renewal)
  log('13. Return order A (3 hours late after renewal)', 'yellow');
  const returnARes = await fetch(baseUrl + '/returns', {
    method: 'POST',
    headers,
    body: JSON.stringify({
      order_id: orderA.id,
      actual_return_time: '2026-07-16 02:59:59',
      is_damaged: 0,
      is_missing: 0,
      remark: '3 hours late after renewal',
    }),
  });
  const returnAData = await returnARes.json();
  const returnRecord = returnAData.data;
  log('  Return completed!', 'green');
  log(`  Expected return time: ${returnRecord.expected_return_time}`, 'green');
  log(`  Late hours: ${returnRecord.late_hours}, late fee: ¥${returnRecord.late_fee}`, 'green');
  const expectedLateHours = 3;
  const expectedLateFee = parseFloat((expectedLateHours * (eq1.daily_rent / 24) * 1.5).toFixed(2));
  assert(returnRecord.late_hours === expectedLateHours, 'Late hours correct (based on renewed expected time)');
  assert(Math.abs(returnRecord.late_fee - expectedLateFee) < 0.01, 'Late fee calculation correct');
  log('');

  // 14. Settle order A
  log('14. Settle order A', 'yellow');
  const settlementARes = await fetch(baseUrl + '/settlements', {
    method: 'POST',
    headers,
    body: JSON.stringify({
      order_id: orderA.id,
      remark: 'Settlement after renewal',
    }),
  });
  const settlementAData = await settlementARes.json();
  const s = settlementAData.data;
  log('  Settlement OK!', 'green');
  log(`  Total rent: ¥${s.total_rent}, late fee: ¥${s.late_fee}, total: ¥${s.total_fee}`, 'green');
  log(`  Deposit deducted: ¥${s.deposit_deducted}, refund: ¥${s.refund_amount}, additional: ¥${s.additional_payment}`, 'green');
  const expectedTotalRentSettle = 5 * eq1.daily_rent;
  const expectedTotalFeeSettle = expectedTotalRentSettle + expectedLateFee;
  const expectedDeductionSettle = Math.min(orderA.deposit, expectedTotalFeeSettle);
  const expectedRefundSettle = Math.max(0, orderA.deposit - expectedDeductionSettle);
  const expectedAdditionalSettle = Math.max(0, expectedTotalFeeSettle - expectedDeductionSettle);
  assert(Math.abs(s.total_rent - expectedTotalRentSettle) < 0.01, 'Total rent correct (5 days after renewal)');
  assert(Math.abs(s.late_fee - expectedLateFee) < 0.01, 'Late fee correct (based on renewed expected return time)');
  assert(Math.abs(s.total_fee - expectedTotalFeeSettle) < 0.01, 'Total fee correct');
  assert(Math.abs(s.deposit_deducted - expectedDeductionSettle) < 0.01, 'Deposit deduction correct');
  assert(Math.abs(s.refund_amount - expectedRefundSettle) < 0.01, 'Refund amount correct');
  assert(Math.abs(s.additional_payment - expectedAdditionalSettle) < 0.01, 'Additional payment correct');
  log('');

  // 15. Verify final order status
  log('15. Verify final order status', 'yellow');
  const finalRes = await fetch(baseUrl + '/orders/' + orderA.id, { headers });
  const finalData = await finalRes.json();
  const finalOrder = finalData.data;
  log(`  Final status: ${finalOrder.status}`, 'green');
  assert(finalOrder.status === 'settled', 'Final status is settled');
  assert(finalOrder.days === 5, 'Final days is 5');
  assert(finalOrder.renewals && finalOrder.renewals.length === 1, 'Final order contains renewal record');
  log('');

  log('==============================================', 'cyan');
  log('ALL TESTS PASSED!', 'green');
  log('==============================================', 'cyan');
  log('');
  log('Test Summary:', 'yellow');
  log('  PASS Test 1: Successful Renewal');
  log('       - Rent calculation correct (2 days -> 5 days)');
  log('       - Period and end date updated correctly');
  log('       - Renewal record created with handler, dates, additional rent');
  log('  PASS Test 2: Conflict Rejection');
  log('       - Conflict with other orders detected correctly');
  log('       - Current order excluded from conflict check');
  log('  PASS Test 3: Return and Settlement after Renewal');
  log('       - Late fee based on updated expected return time');
  log('       - Return check works correctly');
  log('       - Settlement uses renewed total rent (5 days)');
  log('       - All fee calculations correct');
  log('');
  log('Renewal feature fully implemented and tested!', 'green');
  log('');
}

runTests().catch(err => {
  log('Error: ' + err.message, 'red');
  console.error(err);
  process.exit(1);
});
