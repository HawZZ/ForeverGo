for (const button of document.querySelectorAll('.testing [data-copy]')) {
	const field = document.getElementById(button.dataset.copy);
	const status = button.nextElementSibling;
	const { empty, copied, selected } = status.dataset;
	button.hidden = false;
	field.addEventListener('input', () => { status.textContent = ''; });
	button.addEventListener('click', async () => {
		const text = field.value;
		if (!text.trim()) {
			status.textContent = empty;
			return;
		}
		try {
			await navigator.clipboard.writeText(text);
			status.textContent = copied;
		} catch {
			field.focus();
			field.select();
			status.textContent = selected;
		}
	});
}
