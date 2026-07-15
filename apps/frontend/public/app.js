const itemsEl = document.getElementById('items');
const statusEl = document.getElementById('status');
const formEl = document.getElementById('add-form');
const nameEl = document.getElementById('name');

async function loadItems() {
  statusEl.textContent = '';
  try {
    const res = await fetch('/api/items');
    if (!res.ok) throw new Error(`API returned ${res.status}`);
    const items = await res.json();
    itemsEl.innerHTML = items
      .map((item) => `<li>${item.name}</li>`)
      .join('');
  } catch (err) {
    statusEl.textContent = `Could not reach the API: ${err.message}`;
  }
}

formEl.addEventListener('submit', async (e) => {
  e.preventDefault();
  const name = nameEl.value.trim();
  if (!name) return;
  try {
    const res = await fetch('/api/items', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name }),
    });
    if (!res.ok) throw new Error(`API returned ${res.status}`);
    nameEl.value = '';
    await loadItems();
  } catch (err) {
    statusEl.textContent = `Could not add item: ${err.message}`;
  }
});

loadItems();
