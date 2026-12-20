// HUD icons, 24x24. STAT icons are filled shapes that fill from the bottom like a vessel.
// COND icons are line drawings for injuries and conditions.
export const STAT = {
  heart: 'M12 20.6s-7.6-4.6-9.4-9.5A5 5 0 0 1 12 6.6a5 5 0 0 1 9.4 4.5c-1.8 4.9-9.4 9.5-9.4 9.5z',
  meat: 'M15 2.8a6.2 6.2 0 0 1 0 12.4c-.9 0-1.8-.2-2.6-.6l-3.1 3.1a2.1 2.1 0 1 1-2.9 2.9 2.1 2.1 0 1 1-2.9-2.9 2.1 2.1 0 1 1 2.9-2.9l3.1-3.1A6.2 6.2 0 0 1 15 2.8z',
  stomach: 'M9.6 2.2h3.3v4.3c0 1.3.7 1.8 1.9 1.3 3.9-1.6 7 1.2 7 5.6 0 5.3-4.2 8.8-9.4 8.8-2.9 0-5-.9-6.7-2.3-.9.4-1.3 1.2-1.3 2.4H1.6c0-3.4 1.6-5.5 4.2-5.5 1.5 0 2.4.9 3.9.9 1.7 0 2.6-1.1 2.3-2.7-.2-1.1-1-1.9-1.6-3-.6-1-.8-2-.8-3.4z',
  drop: 'M12 2.6S5.4 10.3 5.4 14.7a6.6 6.6 0 0 0 13.2 0C18.6 10.3 12 2.6 12 2.6z',
  egg: 'M12 2.6c3.6 0 6.5 5.7 6.5 10.4a6.5 6.5 0 0 1-13 0C5.5 8.3 8.4 2.6 12 2.6z',
  foot: 'M12 21.6c-2 0-3.4-1.4-3.4-3.2 0-.9.4-1.7 1-2.3L5.9 9.2l1.5-.8 3.3 5.7.5-11.5h1.6l.5 11.5 3.3-5.7 1.5.8-3.7 6.9c.6.6 1 1.4 1 2.3 0 1.8-1.4 3.2-3.4 3.2z'
};
export const COND = {
  exhausted: '<path d="M3 8.5h15v7H3zM18 10.5h2.5v3H18"/><path d="M6 10.8v2.4" stroke-width="2.6"/>',
  bleeding: '<path d="M9 3.5S4.3 9.3 4.3 12.6a4.7 4.7 0 0 0 9.4 0C13.7 9.3 9 3.5 9 3.5z"/><path d="M17.5 8v4M20.5 11v6M17.5 15.5v4"/>',
  broken: '<path d="M8 8l2.6 2.6M13.4 13.4L16 16" stroke-width="3.2"/><circle cx="5.2" cy="7.6" r="1.9"/><circle cx="7.6" cy="5.2" r="1.9"/><circle cx="18.8" cy="16.4" r="1.9"/><circle cx="16.4" cy="18.8" r="1.9"/><path d="M10 14.5l1.4-2.2 1.2 1 1.4-2.3"/>',
  infection: '<circle cx="12" cy="13" r="4.5"/><circle cx="10.6" cy="11.8" r=".9"/><circle cx="13.4" cy="14.4" r=".9"/><path d="M12 8.5V5M15.5 9.5l2-2M8.5 9.5l-2-2M16.5 13H20M7.5 13H4M15.2 16.5l1.8 2M8.8 16.5l-1.8 2"/>',
  poison: '<path d="M12 3a7 7 0 0 0-7 7c0 2.6 1.3 4 2.7 5v3h8.6v-3c1.4-1 2.7-2.4 2.7-5a7 7 0 0 0-7-7z"/><circle cx="9.3" cy="10.5" r="1.3"/><circle cx="14.7" cy="10.5" r="1.3"/><path d="M10.3 18v2.6M13.7 18v2.6"/>',
  starving: '<path d="M9 3v5c0 1 .6 1.5 2 1.2 4-1 7.5 1.4 7.5 5.6 0 3.8-3 6.2-7 6.2-4.600 0-7-2.600-7-6"/><path d="M4 4l16 16"/>',
  dehydrated: '<path d="M12 3.200S6 10.300 6 14.500a6 6 0 0 0 12 0C18 10.300 12 3.200 12 3.200z"/><path d="M4 4l16 16"/>'
};
export const svgStat = (id, path) => `<svg viewBox="0 0 24 24" aria-hidden="true"><defs><clipPath id="${id}C"><rect id="${id}R" x="0" y="0" width="24" height="24"/></clipPath></defs><path class="bg" d="${path}"/><path class="fg" clip-path="url(#${id}C)" d="${path}"/></svg>`;
export const svgCond = k => `<svg viewBox="0 0 24 24" aria-hidden="true">${COND[k]}</svg>`;
