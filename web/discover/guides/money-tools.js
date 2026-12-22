const calculator = document.querySelector('[data-money-tool]');
if (calculator) {
  const rupees = new Intl.NumberFormat('en-IN', {
    style: 'currency', currency: 'INR', minimumFractionDigits: 0, maximumFractionDigits: 2
  });
  const money = n => rupees.format(n);
  const available = (n, label) => n < 0 ? 'Shortfall: ' + money(-n) : label + money(n);
  const tools = {
    salary(pay, fixed, reserve, days) {
      const pool = pay - fixed - reserve;
      return pool < 0 ? available(pool, '') : money(pool) + ' left, about ' + money(pool / days) + ' per day.';
    },
    goal(saved, remaining) {
      const gap = Math.max(0, 100000 - saved);
      return gap ? money(Math.ceil(gap / remaining)) + ' per payday, rounded up. Adjust the last payment to the remaining gap.' : 'Goal reached.';
    },
    housing(pg, flat, setup, months) {
      const diff = Math.round(((pg - flat) * months - setup) * 100) / 100;
      return diff === 0 ? 'Both options cost the same.' :
        (diff > 0 ? 'The flat' : 'The PG') + ' costs ' + money(Math.abs(diff)) + ' less over this stay.';
    },
    rent(pay, other, housing) {
      return available(pay - other - housing, 'Base rent ceiling: ');
    },
    autopay(confirmed, estimated, reserved) {
      return 'Expected payments: ' + money(confirmed + estimated) + '. ' +
        available(reserved - confirmed - estimated, 'Remaining reserve: ');
    },
    orders(paid, refunds, repaid) {
      return refunds + repaid > paid ? 'Check that refunds and repayments belong to these orders.' :
        'Personal spending: ' + money(paid - refunds - repaid);
    },
    petrol(price, mileage, distance, days) {
      return money(price / mileage) + ' per km. Fuel for all trips: ' + money(price / mileage * distance * days);
    },
    wedding(fixed, guests, minimum, rate, reserve) {
      const plates = Math.max(guests, minimum);
      return plates + ' plates. Total including reserve: ' + money(fixed + plates * rate + reserve);
    },
    statement(start, credits, debits, closing) {
      const end = start + credits - debits;
      const gap = Math.round((closing - end) * 100) / 100;
      return 'Calculated closing balance: ' + money(end) + '. ' +
        (gap ? 'Statement is ' + money(Math.abs(gap)) + (gap > 0 ? ' higher.' : ' lower.') : 'Balances match.');
    },
    worth(assets, debts) {
      return 'Net worth: ' + money(assets - debts);
    }
  };
  const fields = [...calculator.querySelectorAll('input')];
  const result = calculator.querySelector('output');
  function refresh() {
    const invalid = fields.find(field => !field.validity.valid);
    result.textContent = invalid ? invalid.labels[0].firstChild.textContent + ' - ' + invalid.validationMessage :
      tools[calculator.dataset.moneyTool](...fields.map(field => field.valueAsNumber));
  }
  calculator.addEventListener('input', refresh);
  calculator.querySelector('button').addEventListener('click', () => {
    fields.forEach(field => { field.value = field.defaultValue; });
    refresh();
  });
  calculator.hidden = false;
  refresh();
}
