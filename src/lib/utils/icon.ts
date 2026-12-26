const RAW_BASE64_MIME_PREFIXES: Array<[string, string]> = [
	['iVBORw0KGgo', 'image/png'],
	['/9j/', 'image/jpeg'],
	['R0lGOD', 'image/gif'],
	['UklGR', 'image/webp'],
	['PHN2Z', 'image/svg+xml'],
	['PD94b', 'image/svg+xml'],
	['AAABAA', 'image/x-icon']
];

const DATA_IMAGE_URI_RE = /^data:image\/[a-z0-9.+-]+(?:;[a-z0-9=+-]+)*,/i;
const RAW_SVG_RE = /^(?:<\?xml[\s\S]*?\?>\s*)?<svg[\s\S]*<\/svg>$/i;
const BASE64_CHARS_RE = /^[A-Za-z0-9+/]+={0,2}$/;

/** Ensure inline SVG has the SVG namespace so browsers render it inside <img>. */
function normalizeSvg(raw: string): string {
	if (/<svg\b[^>]*\bxmlns\s*=/i.test(raw)) {
		return raw;
	}
	return raw.replace(/<svg\b/i, '<svg xmlns="http://www.w3.org/2000/svg"');
}

/**
 * Resolves an app icon string into an `<img>`-compatible `src` when it represents
 * a URL, `data:image/...` URI, raw `<svg>` markup, or raw base64 image payload.
 * Returns `null` for emoji or plain-text icons.
 */
export function getIconImageSrc(icon: string): string | null {
	const trimmed = icon.trim();
	if (!trimmed) return null;

	if (trimmed.startsWith('http://') || trimmed.startsWith('https://') || trimmed.startsWith('/')) {
		return trimmed;
	}

	if (DATA_IMAGE_URI_RE.test(trimmed)) {
		return trimmed;
	}

	if (RAW_SVG_RE.test(trimmed)) {
		const svg = normalizeSvg(trimmed);
		return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
	}

	const compact = trimmed.replace(/\s+/g, '');
	if (compact.length >= 24 && BASE64_CHARS_RE.test(compact)) {
		for (const [prefix, mime] of RAW_BASE64_MIME_PREFIXES) {
			if (compact.startsWith(prefix)) {
				return `data:${mime};base64,${compact}`;
			}
		}
	}

	return null;
}
