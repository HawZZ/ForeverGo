{
	const KEY = 'lang-hint';
	const { lang: current } = document.documentElement;
	const menu = document.querySelector('details.lang');
	const links = [...document.querySelectorAll('.lang a, .langs a')];

	// Storage can be blocked; the hint then comes back on the next page, and nothing else changes.
	const isOff = () => { try { return !!localStorage.getItem(KEY); } catch { return false; } };
	const turnOff = () => { try { localStorage.setItem(KEY, 'off'); } catch {} };

	// Carry the anchor along: ids are the same in every language.
	const follow = (link) => { link.hash = location.hash; turnOff(); };
	links.forEach((link) => link.addEventListener('click', () => follow(link)));

	document.addEventListener('click', ({ target }) => { if (!menu.contains(target)) menu.open = false; });
	menu.addEventListener('keydown', ({ key }) => {
		if (key !== 'Escape' || !menu.open) return;
		menu.open = false;
		menu.querySelector('summary').focus();
	});

	const find = (tag) => {
		const [base, ...rest] = tag.toLowerCase().split('-');
		if (base === 'zh') return rest.some((part) => ['tw', 'hk', 'mo', 'hant'].includes(part)) ? 'zh-TW' : 'zh-CN';
		return links.find(({ hreflang }) => hreflang.toLowerCase().split('-')[0] === base)?.hreflang;
	};
	const wanted = navigator.languages.map(find).find(Boolean);

	if (wanted && wanted !== current && !isOff()) {
		const { href, dataset } = links.find(({ hreflang }) => hreflang === wanted);
		const hint = document.createElement('aside');
		const link = document.createElement('a');
		const close = document.createElement('button');

		Object.assign(hint, { className: 'lang-hint', lang: wanted });
		Object.assign(link, { href, hreflang: wanted, textContent: dataset.hint });
		Object.assign(close, { type: 'button', textContent: '✕' });
		close.setAttribute('aria-label', dataset.close);
		link.addEventListener('click', () => follow(link));
		close.addEventListener('click', () => { turnOff(); hint.remove(); });
		hint.append(link, close);
		document.body.append(hint);
	}
}
