<script lang="ts">
	interface DiskMetric {
		fs: string;
		mount: string;
		name: string;
		used: number;
		total: number;
		unit: 'GB' | 'TB';
		usePercent: number;
	}

	interface SystemMetricsResponse {
		cpu: number;
		cpuHistory?: number[];
		ram?: {
			used: number;
			total: number;
			unit: string;
			percent: number;
		};
		ramHistory?: number[];
		ramUsed: number;
		ramTotal: number;
		diskUsed: number;
		diskTotal: number;
		disks?: DiskMetric[];
		timestamp: number;
	}

	interface Props {
		initialMetrics?: SystemMetricsResponse | null;
	}

	let { initialMetrics = null }: Props = $props();

	let cpuVal = $state(0);
	let cpuHistory = $state<number[]>([]);

	let ramVal = $state({
		used: 0,
		total: 0,
		unit: 'GB',
		percent: 0
	});
	let ramHistory = $state<number[]>([]);

	let disks = $state<DiskMetric[]>([]);

	const MAX_HISTORY = 30;

	function applyMetrics(data: SystemMetricsResponse) {
		cpuVal = Math.round(data.cpu ?? 0);
		if (Array.isArray(data.cpuHistory) && data.cpuHistory.length > 0) {
			cpuHistory = data.cpuHistory;
		} else if (cpuHistory.length === 0) {
			cpuHistory = [cpuVal];
		} else {
			cpuHistory = [...cpuHistory.slice(-(MAX_HISTORY - 1)), cpuVal];
		}

		const ramUsed = data.ram?.used ?? data.ramUsed ?? 0;
		const ramTotal = data.ram?.total ?? data.ramTotal ?? 0;
		const ramUnit = data.ram?.unit ?? 'GB';
		const ramPercent =
			data.ram?.percent ?? (ramTotal > 0 ? Math.round((ramUsed / ramTotal) * 100) : 0);

		ramVal = {
			used: ramUsed,
			total: ramTotal,
			unit: ramUnit,
			percent: ramPercent
		};

		if (Array.isArray(data.ramHistory) && data.ramHistory.length > 0) {
			ramHistory = data.ramHistory;
		} else if (ramHistory.length === 0) {
			ramHistory = [ramPercent];
		} else {
			ramHistory = [...ramHistory.slice(-(MAX_HISTORY - 1)), ramPercent];
		}

		if (Array.isArray(data.disks) && data.disks.length > 0) {
			disks = data.disks;
		} else {
			const diskUsed = data.diskUsed ?? 0;
			const diskTotal = data.diskTotal ?? 0;
			const diskPercent = diskTotal > 0 ? Math.round((diskUsed / diskTotal) * 100) : 0;
			disks = [
				{
					fs: 'root',
					mount: '/',
					name: 'ROOT',
					used: diskUsed,
					total: diskTotal,
					unit: 'GB',
					usePercent: diskPercent
				}
			];
		}
	}

	$effect.pre(() => {
		if (initialMetrics) {
			applyMetrics(initialMetrics);
		}
	});

	async function fetchMetrics() {
		try {
			const response = await fetch('/api/metrics/system');
			if (response.ok) {
				const data: SystemMetricsResponse = await response.json();
				applyMetrics(data);
			}
		} catch (error) {
			console.error('Failed to fetch system metrics:', error);
		}
	}

	$effect(() => {
		fetchMetrics();
		const interval = setInterval(fetchMetrics, 2000);
		return () => clearInterval(interval);
	});

	interface SparklineData {
		linePath: string;
		areaPath: string;
		lastPoint: { x: number; y: number } | null;
	}

	function generateSparkline(history: number[], width = 200, height = 56): SparklineData {
		if (!history || history.length === 0) {
			return { linePath: '', areaPath: '', lastPoint: null };
		}

		const padding = 3;
		const availableHeight = height - padding * 2;
		const maxPoints = Math.max(history.length, 2);

		const points = history.map((val, idx) => {
			const x = (idx / (maxPoints - 1)) * width;
			const clamped = Math.min(100, Math.max(0, val));
			const y = height - padding - (clamped / 100) * availableHeight;
			return { x: parseFloat(x.toFixed(1)), y: parseFloat(y.toFixed(1)) };
		});

		if (points.length === 1) {
			points.push({ x: width, y: points[0].y });
		}

		const linePath = points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${p.x} ${p.y}`).join(' ');
		const first = points[0];
		const last = points[points.length - 1];
		const areaPath = `${linePath} L ${last.x} ${height} L ${first.x} ${height} Z`;

		return { linePath, areaPath, lastPoint: last };
	}

	let cpuSpark = $derived(generateSparkline(cpuHistory, 200, 56));
	let ramSpark = $derived(generateSparkline(ramHistory, 200, 56));

	let cpuAvg = $derived(
		cpuHistory.length > 0
			? Math.round(cpuHistory.reduce((a, b) => a + b, 0) / cpuHistory.length)
			: cpuVal
	);
	let cpuMax = $derived(cpuHistory.length > 0 ? Math.max(...cpuHistory) : cpuVal);
	let ramFree = $derived(Math.max(0, parseFloat((ramVal.total - ramVal.used).toFixed(1))));

	function getStatusColor(percentage: number): string {
		if (percentage < 60) return 'var(--nes-lime)';
		if (percentage < 85) return 'var(--nes-yellow)';
		return 'var(--nes-red)';
	}

	function formatValue(value: number): string {
		return Number.isInteger(value) ? value.toString() : value.toFixed(1);
	}

	let diskGridClass = $derived(
		disks.length === 1
			? 'grid-cols-1'
			: disks.length === 2
				? 'grid-cols-1 sm:grid-cols-2'
				: disks.length === 3
					? 'grid-cols-1 sm:grid-cols-2 lg:grid-cols-3'
					: 'grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4'
	);
</script>

{#snippet sparklineSvg(id: string, color: string, data: SparklineData)}
	<div class="h-14 sm:h-16 w-full bg-[#121212] border border-mac-platinum-dark overflow-hidden">
		<svg class="w-full h-full block" viewBox="0 0 200 56" preserveAspectRatio="none">
			<defs>
				<linearGradient {id} x1="0" y1="0" x2="0" y2="1">
					<stop offset="0%" stop-color={color} stop-opacity="0.34" />
					<stop offset="100%" stop-color={color} stop-opacity="0.02" />
				</linearGradient>
			</defs>
			<!-- Horizontal guides: 25%, 50%, 75% -->
			<line
				x1="0"
				y1="42"
				x2="200"
				y2="42"
				stroke="var(--mac-platinum-dark)"
				stroke-dasharray="2 3"
				stroke-width="0.5"
			/>
			<line
				x1="0"
				y1="28"
				x2="200"
				y2="28"
				stroke="var(--mac-platinum-dark)"
				stroke-dasharray="3 3"
				stroke-width="0.65"
			/>
			<line
				x1="0"
				y1="14"
				x2="200"
				y2="14"
				stroke="var(--mac-platinum-dark)"
				stroke-dasharray="2 3"
				stroke-width="0.5"
			/>
			<!-- Vertical time guides: 15s, 30s, 45s -->
			<line x1="50" y1="0" x2="50" y2="56" stroke="var(--mac-platinum-darker)" stroke-width="0.5" />
			<line
				x1="100"
				y1="0"
				x2="100"
				y2="56"
				stroke="var(--mac-platinum-darker)"
				stroke-width="0.5"
			/>
			<line
				x1="150"
				y1="0"
				x2="150"
				y2="56"
				stroke="var(--mac-platinum-darker)"
				stroke-width="0.5"
			/>

			{#if data.areaPath}
				<path d={data.areaPath} fill="url(#{id})" />
			{/if}
			{#if data.linePath}
				<path
					d={data.linePath}
					fill="none"
					stroke={color}
					stroke-width="1.75"
					stroke-linecap="round"
					stroke-linejoin="round"
				/>
			{/if}
			{#if data.lastPoint}
				<circle cx={data.lastPoint.x} cy={data.lastPoint.y} r="2.25" fill={color} />
			{/if}
		</svg>
	</div>
{/snippet}

{#snippet cpuCard()}
	<div class="card-mac-inset p-3.5 sm:p-4 flex flex-col gap-3">
		<div class="flex items-center justify-between gap-2">
			<div class="flex items-center gap-2 min-w-0">
				<svg
					class="w-3.5 h-3.5 shrink-0 text-nes-cyan"
					viewBox="0 0 16 16"
					fill="none"
					aria-hidden="true"
				>
					<rect x="4" y="4" width="8" height="8" fill="currentColor" opacity="0.25" />
					<rect x="4" y="4" width="8" height="8" stroke="currentColor" stroke-width="1.5" />
					<rect x="6" y="6" width="4" height="4" fill="currentColor" />
					<path
						d="M6 1v3M10 1v3M6 12v3M10 12v3M1 6h3M1 10h3M12 6h3M12 10h3"
						stroke="currentColor"
						stroke-width="1.5"
					/>
				</svg>
				<span class="font-system text-[10px] sm:text-xs text-mac-primary tracking-wide">CPU</span>
			</div>
			<span
				class="font-terminal text-3xl sm:text-4xl font-bold text-nes-cyan phosphor-glow leading-none tabular-nums"
			>
				{cpuVal}%
			</span>
		</div>

		{@render sparklineSvg('cpu-spark-grad', 'var(--nes-cyan)', cpuSpark)}

		<div
			class="flex items-center justify-between gap-3 pt-2 border-t border-mac-platinum-dark font-terminal leading-none tabular-nums text-[15px]"
		>
			<div class="flex items-center gap-3 text-mac-secondary whitespace-nowrap">
				<span><span class="text-mac-muted mr-1">AVG</span>{cpuAvg}%</span>
				<span><span class="text-mac-muted mr-1">PEAK</span>{cpuMax}%</span>
			</div>
			<span class="text-mac-dim text-[13px] whitespace-nowrap">60s</span>
		</div>
	</div>
{/snippet}

{#snippet ramCard()}
	<div class="card-mac-inset p-3.5 sm:p-4 flex flex-col gap-3">
		<div class="flex items-center justify-between gap-2">
			<div class="flex items-center gap-2 min-w-0">
				<svg
					class="w-3.5 h-3.5 shrink-0 text-nes-teal"
					viewBox="0 0 16 16"
					fill="none"
					aria-hidden="true"
				>
					<rect x="1.5" y="4" width="13" height="7" fill="currentColor" opacity="0.2" />
					<rect x="1.5" y="4" width="13" height="7" stroke="currentColor" stroke-width="1.5" />
					<path
						d="M4.5 6.5v2M8 6.5v2M11.5 6.5v2M4 11v2.5M8 11v2.5M12 11v2.5"
						stroke="currentColor"
						stroke-width="1.5"
					/>
				</svg>
				<span class="font-system text-[10px] sm:text-xs text-mac-primary tracking-wide">RAM</span>
			</div>
			<span
				class="font-terminal text-3xl sm:text-4xl font-bold text-nes-teal phosphor-glow leading-none tabular-nums"
			>
				{ramVal.percent}%
			</span>
		</div>

		{@render sparklineSvg('ram-spark-grad', 'var(--nes-teal)', ramSpark)}

		<div
			class="flex items-center justify-between gap-3 pt-2 border-t border-mac-platinum-dark font-terminal leading-none tabular-nums text-[15px]"
		>
			<div class="flex items-center gap-3 text-mac-secondary whitespace-nowrap">
				<span
					><span class="text-mac-muted mr-1">USED</span>{formatValue(
						ramVal.used
					)}{ramVal.unit}</span
				>
				<span><span class="text-mac-muted mr-1">FREE</span>{formatValue(ramFree)}{ramVal.unit}</span
				>
			</div>
			<span class="text-mac-muted whitespace-nowrap">{formatValue(ramVal.total)}{ramVal.unit}</span>
		</div>
	</div>
{/snippet}

{#snippet diskCard(disk: DiskMetric)}
	{@const free = Math.max(0, parseFloat((disk.total - disk.used).toFixed(1)))}
	{@const statusColor = getStatusColor(disk.usePercent)}
	{@const isWarn = disk.usePercent >= 85}
	<div class="card-mac-inset p-3.5 sm:p-4 flex flex-col justify-between gap-3">
		<!-- Header: Disk Name + Mount + % -->
		<div class="flex items-start justify-between gap-2 min-w-0">
			<div class="flex flex-col gap-1 min-w-0">
				<div class="flex items-center gap-2 min-w-0">
					<span
						class="w-2 h-2 shrink-0 inline-block"
						style="background-color: {statusColor};"
						aria-hidden="true"
					></span>
					<span
						class="font-system text-[10px] sm:text-xs text-mac-primary tracking-wide truncate"
						title="{disk.name} ({disk.mount})"
					>
						{disk.mount === '/' ? 'ROOT DISK' : disk.name}
					</span>
					{#if isWarn}
						<span
							class="font-system text-[7px] px-1 py-0.5 shrink-0 border"
							style="color: {statusColor}; border-color: {statusColor};"
						>
							{disk.usePercent >= 95 ? 'CRIT' : 'WARN'}
						</span>
					{/if}
				</div>
				<span
					class="font-terminal text-[13px] leading-none text-mac-muted truncate pl-4"
					title={disk.mount}
				>
					{disk.mount}
				</span>
			</div>

			<span
				class="font-terminal text-3xl font-bold phosphor-glow leading-none tabular-nums shrink-0"
				style="color: {statusColor};"
			>
				{disk.usePercent}%
			</span>
		</div>

		<!-- Segmented Bar (single recessed trough, no double card box) -->
		<div class="h-5 w-full bg-[#121212] border border-mac-platinum-dark relative overflow-hidden">
			<div
				class="h-full transition-all duration-300 relative"
				style="width: {disk.usePercent}%; background: linear-gradient(90deg, rgba(255,255,255,0.08) 0%, {statusColor} 100%);"
			>
				<div
					class="absolute inset-0 opacity-45"
					style="background-image: repeating-linear-gradient(90deg, transparent, transparent 4px, #121212 4px, #121212 6px);"
				></div>
			</div>
			<div
				class="absolute top-0 bottom-0 left-1/4 w-px bg-mac-platinum-dark/70 pointer-events-none"
			></div>
			<div
				class="absolute top-0 bottom-0 left-1/2 w-px bg-mac-platinum-dark/90 pointer-events-none"
			></div>
			<div
				class="absolute top-0 bottom-0 left-3/4 w-px bg-mac-platinum-dark/70 pointer-events-none"
			></div>
		</div>

		<!-- Tabular Footer: never wraps awkwardly, identical height across all cards -->
		<div
			class="grid grid-cols-3 gap-2 pt-2 border-t border-mac-platinum-dark font-terminal leading-none tabular-nums"
		>
			<div class="flex flex-col gap-0.5 min-w-0">
				<span class="text-[11px] text-mac-muted">USED</span>
				<span class="text-[15px] text-mac-primary whitespace-nowrap"
					>{formatValue(disk.used)}{disk.unit}</span
				>
			</div>
			<div class="flex flex-col gap-0.5 min-w-0">
				<span class="text-[11px] text-mac-muted">FREE</span>
				<span class="text-[15px] text-mac-secondary whitespace-nowrap"
					>{formatValue(free)}{disk.unit}</span
				>
			</div>
			<div class="flex flex-col gap-0.5 min-w-0 text-right">
				<span class="text-[11px] text-mac-muted">TOTAL</span>
				<span class="text-[15px] text-mac-muted whitespace-nowrap"
					>{formatValue(disk.total)}{disk.unit}</span
				>
			</div>
		</div>
	</div>
{/snippet}

<div class="card-mac p-0 overflow-hidden">
	<!-- Window Title Bar -->
	<div class="window-title flex items-center justify-between px-3 py-1.5 sm:py-2">
		<span class="font-system text-[9px] sm:text-xs">SYSTEM TELEMETRY MONITOR</span>
		<div class="flex items-center gap-2">
			<span class="font-terminal text-[13px] leading-none text-mac-muted">LIVE · 2s</span>
			<div class="w-2 h-2 bg-nes-lime animate-pulse-pixel"></div>
		</div>
	</div>

	<!-- Telemetry Body -->
	<div class="p-3 sm:p-4 bg-mac-dark dither-mac flex flex-col gap-4">
		{#if disks.length <= 2}
			<div
				class="grid gap-3 {disks.length === 1
					? 'grid-cols-1 md:grid-cols-3'
					: 'grid-cols-1 sm:grid-cols-2 xl:grid-cols-4'}"
			>
				{@render cpuCard()}
				{@render ramCard()}
				{#each disks as disk, idx (disk.mount + idx)}
					{@render diskCard(disk)}
				{/each}
			</div>
		{:else}
			<div class="grid grid-cols-1 md:grid-cols-2 gap-3">
				{@render cpuCard()}
				{@render ramCard()}
			</div>

			<div class="flex flex-col gap-2.5">
				<div class="flex items-center gap-2">
					<svg
						class="w-3.5 h-3.5 shrink-0 text-nes-yellow"
						viewBox="0 0 16 16"
						fill="none"
						aria-hidden="true"
					>
						<rect x="2" y="2.5" width="12" height="11" stroke="currentColor" stroke-width="1.5" />
						<line x1="2" y1="8" x2="14" y2="8" stroke="currentColor" stroke-width="1.5" />
						<rect x="4" y="4.5" width="2" height="1.5" fill="currentColor" />
						<rect x="4" y="10" width="2" height="1.5" fill="currentColor" />
					</svg>
					<span class="font-system text-[9px] sm:text-[10px] text-mac-primary tracking-wide">
						STORAGE ARRAYS
					</span>
					<span class="font-terminal text-[13px] leading-none text-mac-muted">({disks.length})</span
					>
				</div>

				<div class="grid {diskGridClass} gap-3">
					{#each disks as disk, idx (disk.mount + idx)}
						{@render diskCard(disk)}
					{/each}
				</div>
			</div>
		{/if}
	</div>
</div>
