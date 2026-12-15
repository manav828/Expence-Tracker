const guests = [...document.querySelectorAll('.trip-example input')];
const tripResult = document.querySelector('#trip-result');
const rupees = amount => '₹' + amount.toLocaleString('en-IN');
function showTripShares() {
  const dinner = 1200 / guests.filter(input => input.checked).length;
  for (const input of guests) {
    input.parentElement.querySelector('b').textContent = rupees(200 + (input.checked ? dinner : 0));
  }
  tripResult.textContent = 'You get ' + rupees(1800 - dinner) + ' back. Your share is ' + rupees(200 + dinner) + '.';
}
for (const input of guests) input.addEventListener('change', () => {
  showTripShares();
  if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
    tripResult.animate([{transform:'scale(.96)'},{transform:'scale(1)'}], {duration:300,easing:'ease-out'});
  }
});
showTripShares();
