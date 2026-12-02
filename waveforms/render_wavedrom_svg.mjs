#!/usr/bin/env node
/**
 * 零依赖标准 WaveDrom JSON 校验与高清 SVG 波形渲染器
 * 严格支持标准 WaveDrom 字段：head, foot, config, signal, data, node, edge
 */

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const JSON_DIR = path.join(__dirname, 'json');
const SVG_DIR = path.join(__dirname, 'svg');

const VALID_WAVE_CHARS = new Set([
  '0', '1', 'p', 'P', 'n', 'N', 'x', 'z',
  '=', '2', '3', '4', '5', '6', '7', '8', '9',
  '.', '|',
]);

const DATA_START_CHARS = new Set(['=', '2', '3', '4', '5', '6', '7', '8', '9']);

// 多色数据总线块色板（浅底深框，确保印刷/屏幕对比度）
const DATA_STYLES = {
  '=': { fill: '#F8FAFC', stroke: '#475569', text: '#0F172A' },
  '2': { fill: '#FEF3C7', stroke: '#D97706', text: '#78350F' },
  '3': { fill: '#DCFCE7', stroke: '#16A34A', text: '#14532D' },
  '4': { fill: '#DBEAFE', stroke: '#2563EB', text: '#1E3A8A' },
  '5': { fill: '#EDE9FE', stroke: '#7C3AED', text: '#4C1D95' },
  '6': { fill: '#CCFBF1', stroke: '#0D9488', text: '#134E4A' },
  '7': { fill: '#FFEDD5', stroke: '#EA580C', text: '#7C2D12' },
  '8': { fill: '#FEE2E2', stroke: '#DC2626', text: '#7F1D1D' },
  '9': { fill: '#E2E8F0', stroke: '#64748B', text: '#1E293B' },
};

const FONT_FAMILY = "'Microsoft YaHei', 'PingFang SC', 'Noto Sans CJK SC', 'Segoe UI', Consolas, monospace, sans-serif";

function escapeXml(str) {
  return String(str)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
}

function estimateTextWidth(str, fontSize) {
  let units = 0;
  for (const ch of String(str)) {
    const code = ch.codePointAt(0);
    if (code > 0x2e80) {
      units += 1.04; // CJK / 全角
    } else if (ch === ' ' || ch === 'i' || ch === 'l' || ch === '|' || ch === ':') {
      units += 0.38;
    } else if (ch >= 'A' && ch <= 'Z') {
      units += 0.66;
    } else {
      units += 0.58;
    }
  }
  return units * fontSize;
}

/**
 * 展平 signal 数组，保留分组信息
 * 返回 { rows, groups }
 */
function flattenSignals(signalTree) {
  const rows = [];
  const groups = [];

  function walk(node, depth, groupPath) {
    if (Array.isArray(node)) {
      if (node.length === 0) return;
      const groupName = typeof node[0] === 'string' ? node[0] : '';
      const startRow = rows.length;
      const startIdx = typeof node[0] === 'string' ? 1 : 0;
      for (let i = startIdx; i < node.length; i++) {
        walk(node[i], depth + 1, groupName ? [...groupPath, groupName] : groupPath);
      }
      const endRow = rows.length - 1;
      if (groupName && endRow >= startRow) {
        groups.push({ name: groupName, startRow, endRow, depth: depth + 1 });
      }
    } else if (node && typeof node === 'object') {
      rows.push({
        isSpacer: Object.keys(node).length === 0 || (!node.name && !node.wave),
        name: node.name || '',
        wave: node.wave || '',
        data: Array.isArray(node.data) ? node.data : [],
        node: typeof node.node === 'string' ? node.node : '',
        depth,
      });
    } else {
      throw new Error(`非法 signal 节点类型: ${typeof node}`);
    }
  }

  for (const item of signalTree) {
    walk(item, 0, []);
  }
  return { rows, groups };
}

/**
 * 解析并校验单条信号波串
 */
function parseAndValidateSignal(row, fileName) {
  if (row.isSpacer) {
    return { tokens: [], dataCountExpected: 0, maxCycles: 0 };
  }
  if (typeof row.wave !== 'string') {
    throw new Error(`[${fileName}] 信号 "${row.name}" 缺少字符串类型的 wave`);
  }

  const chars = [...row.wave];
  let expectedDataCount = 0;
  let lastType = '0';

  for (let i = 0; i < chars.length; i++) {
    const ch = chars[i];
    if (!VALID_WAVE_CHARS.has(ch)) {
      throw new Error(`[${fileName}] 信号 "${row.name}" 第 ${i} 拍存在非法 wave 字符: "${ch}"`);
    }
    if (DATA_START_CHARS.has(ch)) {
      expectedDataCount++;
      lastType = ch;
    } else if (ch !== '.' && ch !== '|') {
      lastType = ch;
    }
  }

  if (row.data.length !== expectedDataCount) {
    throw new Error(
      `[${fileName}] 信号 "${row.name}" data 数量(${row.data.length}) 与 wave 数据段数量(${expectedDataCount}) 不匹配！wave="${row.wave}"`
    );
  }

  // 构建合并段：对于连续的 data+`.` 合并；同时保留每个周期的状态用于绘制电平、时钟和断层
  const segments = [];
  let dataIdx = 0;
  let prevState = null;

  for (let i = 0; i < chars.length; i++) {
    const ch = chars[i];
    if (ch === '|') {
      segments.push({ type: '|', start: i, len: 1, carryState: prevState });
      continue;
    }
    if (ch === '.') {
      if (segments.length === 0) {
        throw new Error(`[${fileName}] 信号 "${row.name}" 不能以 "." 开头`);
      }
      // 如果前一个是 '|'，寻找再往前最近的有效段并延续其状态为新段或直接延展
      const lastSeg = segments[segments.length - 1];
      if (lastSeg.type === '|') {
        segments.push({
          type: prevState || '0',
          start: i,
          len: 1,
          isContinuedAfterBreak: true,
          label: null,
        });
      } else {
        lastSeg.len += 1;
      }
      continue;
    }
    if (DATA_START_CHARS.has(ch)) {
      const label = row.data[dataIdx++];
      segments.push({ type: ch, start: i, len: 1, label });
      prevState = ch;
      continue;
    }
    // 普通时钟或电平 (0, 1, p, P, n, N, x, z)
    segments.push({ type: ch, start: i, len: 1 });
    prevState = ch;
  }

  return { chars, segments, maxCycles: chars.length };
}

/**
 * 解析 node / edge 标注
 */
function collectNodesAndEdges(rows, rawEdge) {
  const nodeMap = new Map();
  for (let r = 0; r < rows.length; r++) {
    const nodeStr = rows[r].node;
    if (!nodeStr) continue;
    for (let c = 0; c < nodeStr.length; c++) {
      const ch = nodeStr[c];
      if (ch !== '.' && ch !== ' ') {
        nodeMap.set(ch, { row: r, cycle: c });
      }
    }
  }

  const edges = [];
  if (Array.isArray(rawEdge)) {
    const re = /^([A-Za-z0-9_])(<)?([-~])(\|)?([-~])?(>)?([A-Za-z0-9_])(?:\s+(.*))?$/;
    for (const item of rawEdge) {
      if (typeof item !== 'string') continue;
      const m = item.trim().match(re);
      if (!m) continue;
      const fromKey = m[1];
      const leftArrow = Boolean(m[2]);
      const lineChar = m[3];
      const rightArrow = Boolean(m[6]);
      const toKey = m[7];
      const text = (m[8] || '').trim();
      const from = nodeMap.get(fromKey);
      const to = nodeMap.get(toKey);
      if (from && to) {
        edges.push({
          from,
          to,
          dashed: lineChar === '~',
          leftArrow,
          rightArrow,
          text,
        });
      }
    }
  }
  return { nodeMap, edges };
}

/**
 * 将文本智能排布进数据块（最多 2 行，自适应字号）
 */
function layoutDataText(rawText, boxWidth, boxHeight) {
  const str = String(rawText ?? '');
  if (!str) return { lines: [], fontSize: 11 };

  let lines = str.split('\n').map((s) => s.trim()).filter(Boolean);
  if (lines.length === 0) return { lines: [], fontSize: 11 };

  const availW = Math.max(12, boxWidth - 10);

  // 如果只有 1 行且超过宽度很多，且内部存在空格，则尝试智能拆成两行
  if (lines.length === 1 && estimateTextWidth(lines[0], 10.5) > availW && lines[0].includes(' ')) {
    const s = lines[0];
    const mid = Math.floor(s.length / 2);
    let bestIdx = -1;
    let bestDist = Infinity;
    for (let i = 1; i < s.length - 1; i++) {
      if (s[i] === ' ') {
        const d = Math.abs(i - mid);
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
    }
    if (bestIdx > 0) {
      lines = [s.slice(0, bestIdx).trim(), s.slice(bestIdx + 1).trim()];
    }
  }

  let fontSize = lines.length > 1 ? 10.2 : 11;
  const maxLineW = () => Math.max(...lines.map((l) => estimateTextWidth(l, fontSize)));

  while (maxLineW() > availW && fontSize > 7.8) {
    fontSize -= 0.4;
  }

  return { lines, fontSize: Number(fontSize.toFixed(1)) };
}

/**
 * 渲染单个 WaveDrom JSON 为完整 SVG 字符串
 */
function renderWaveDromSvg(jsonObj, fileName) {
  if (!jsonObj || !Array.isArray(jsonObj.signal)) {
    throw new Error(`[${fileName}] 缺少有效的 signal 数组`);
  }

  const hscale = Number(jsonObj.config?.hscale || 1.0);
  const slotW = Math.round(52 * hscale);
  const rowH = 38;
  const spacerH = 14;
  const waveAmpTop = 8;
  const waveAmpBot = 30;
  const waveMid = 19;

  const { rows, groups } = flattenSignals(jsonObj.signal);
  const parsedRows = rows.map((r) => parseAndValidateSignal(r, fileName));
  const maxCycles = Math.max(1, ...parsedRows.map((p) => p.maxCycles));
  const { edges } = collectNodesAndEdges(rows, jsonObj.edge);

  // 计算左侧标签列宽
  const maxDepth = Math.max(0, ...rows.map((r) => r.depth));
  let maxNameW = 90;
  for (const r of rows) {
    if (!r.isSpacer && r.name) {
      maxNameW = Math.max(maxNameW, estimateTextWidth(r.name, 12.5) + 18);
    }
  }
  const groupColW = maxDepth > 0 ? maxDepth * 26 + 12 : 0;
  const leftPad = 20;
  const waveX0 = Math.round(leftPad + groupColW + maxNameW);
  const waveW = maxCycles * slotW;
  const rightPad = 24;
  const totalW = waveX0 + waveW + rightPad;

  // 头部与尾部高度
  const headText = jsonObj.head?.text ? String(jsonObj.head.text) : '';
  const hasTock = jsonObj.head?.tock !== undefined;
  const headH = (headText ? 34 : 10) + (hasTock ? 18 : 0);

  const footText = jsonObj.foot?.text ? String(jsonObj.foot.text) : '';
  const footLines = footText ? footText.split('\n') : [];
  const footH = footLines.length > 0 ? 18 + footLines.length * 18 : 14;

  // 计算每一行的 Y 起点
  const rowY = [];
  let curY = headH;
  for (const r of rows) {
    rowY.push(curY);
    curY += r.isSpacer ? spacerH : rowH;
  }
  const waveAreaBottom = curY;
  const totalH = waveAreaBottom + footH;

  const parts = [];
  parts.push(
    `<svg xmlns="http://www.w3.org/2000/svg" width="${totalW}" height="${totalH}" viewBox="0 0 ${totalW} ${totalH}">`
  );

  // 全局样式与箭标定义
  parts.push(`<defs>
    <style>
      .wd-title { font: 700 15px ${FONT_FAMILY}; fill: #0F172A; }
      .wd-tock  { font: 500 10.5px ${FONT_FAMILY}; fill: #64748B; }
      .wd-name  { font: 600 12.5px ${FONT_FAMILY}; fill: #1E293B; }
      .wd-grp   { font: 600 11px ${FONT_FAMILY}; fill: #475569; }
      .wd-foot  { font: 400 11.5px ${FONT_FAMILY}; fill: #475569; }
      .wd-edge  { font: 600 10.5px ${FONT_FAMILY}; fill: #B91C1C; }
      .wd-grid  { stroke: #E2E8F0; stroke-width: 1; stroke-dasharray: 2,3; }
      .wd-wire  { fill: none; stroke: #0F172A; stroke-width: 1.7; stroke-linecap: round; stroke-linejoin: round; }
      .wd-clk   { fill: none; stroke: #0F172A; stroke-width: 1.5; stroke-linecap: square; stroke-linejoin: miter; }
      .wd-z     { fill: none; stroke: #0284C7; stroke-width: 1.6; }
    </style>
    <pattern id="wd-hatch" width="6" height="6" patternTransform="rotate(45 0 0)" patternUnits="userSpaceOnUse">
      <rect width="6" height="6" fill="#F1F5F9"/>
      <line x1="0" y1="0" x2="0" y2="6" stroke="#94A3B8" stroke-width="1.6"/>
    </pattern>
    <marker id="wd-arrow-end" viewBox="0 0 10 10" refX="8.5" refY="5" markerWidth="6.5" markerHeight="6.5" orient="auto-start-reverse">
      <path d="M 1 1.5 L 9 5 L 1 8.5 z" fill="#DC2626"/>
    </marker>
    <marker id="wd-clk-up" viewBox="0 0 8 8" refX="4" refY="4" markerWidth="5" markerHeight="5" orient="auto">
      <path d="M 1 7 L 4 1 L 7 7 z" fill="#0F172A"/>
    </marker>
    <marker id="wd-clk-dn" viewBox="0 0 8 8" refX="4" refY="4" markerWidth="5" markerHeight="5" orient="auto">
      <path d="M 1 1 L 4 7 L 7 1 z" fill="#0F172A"/>
    </marker>
  </defs>`);

  // 白色卡片底框
  parts.push(`<rect x="0" y="0" width="${totalW}" height="${totalH}" rx="8" fill="#FFFFFF" stroke="#CBD5E1" stroke-width="1"/>`);

  // 头部标题
  if (headText) {
    parts.push(`<text x="${leftPad}" y="25" class="wd-title">${escapeXml(headText)}</text>`);
    parts.push(`<line x1="${leftPad}" y1="34" x2="${totalW - rightPad}" y2="34" stroke="#E2E8F0" stroke-width="1"/>`);
  }

  // 周期号 (tock)
  if (hasTock) {
    const startNum = Number(jsonObj.head.tock) || 0;
    const tockY = headH - 5;
    for (let c = 0; c < maxCycles; c++) {
      const cx = waveX0 + c * slotW + slotW / 2;
      parts.push(`<text x="${cx}" y="${tockY}" text-anchor="middle" class="wd-tock">${startNum + c}</text>`);
    }
  }

  // 纵向节拍网格线
  for (let c = 0; c <= maxCycles; c++) {
    const gx = waveX0 + c * slotW;
    parts.push(`<line x1="${gx}" y1="${headH}" x2="${gx}" y2="${waveAreaBottom}" class="wd-grid"/>`);
  }

  // 左侧分组竖括号与标签
  for (const g of groups) {
    const yStart = rowY[g.startRow] + 4;
    const lastR = rows[g.endRow];
    const yEnd = rowY[g.endRow] + (lastR.isSpacer ? spacerH : rowH) - 4;
    const gx = leftPad + (g.depth - 1) * 26 + 10;
    parts.push(
      `<path d="M ${gx + 6} ${yStart} L ${gx} ${yStart} L ${gx} ${yEnd} L ${gx + 6} ${yEnd}" fill="none" stroke="#64748B" stroke-width="1.4"/>`
    );
    const midY = (yStart + yEnd) / 2;
    parts.push(
      `<text x="${gx - 7}" y="${midY}" text-anchor="middle" dominant-baseline="middle" transform="rotate(-90 ${gx - 7} ${midY})" class="wd-grp">${escapeXml(g.name)}</text>`
    );
  }

  // 逐行绘制信号名与波形
  for (let r = 0; r < rows.length; r++) {
    const row = rows[r];
    const y0 = rowY[r];
    if (row.isSpacer) continue;

    // 淡斑马条纹提升可读性
    if (r % 2 === 1) {
      parts.push(`<rect x="${waveX0}" y="${y0}" width="${waveW}" height="${rowH}" fill="#F8FAFC" opacity="0.55"/>`);
    }

    // 信号名
    parts.push(
      `<text x="${waveX0 - 10}" y="${y0 + waveMid + 4}" text-anchor="end" class="wd-name">${escapeXml(row.name)}</text>`
    );

    const { segments } = parsedRows[r];
    const yTop = y0 + waveAmpTop;
    const yBot = y0 + waveAmpBot;
    const yMid = y0 + waveMid;
    const slope = 3.5;

    let prevLevel = null; // '0' | '1' | 'z' | 'x' | 'data' | null
    const breakCycles = [];

    for (let sIdx = 0; sIdx < segments.length; sIdx++) {
      const seg = segments[sIdx];
      const xStart = waveX0 + seg.start * slotW;
      const segW = seg.len * slotW;
      const xEnd = xStart + segW;

      if (seg.type === '|') {
        // 先画出穿过该拍的延续线，再记录断层遮罩位置（后绘制确保覆盖波形）
        if (prevLevel === '0') {
          parts.push(`<line x1="${xStart}" y1="${yBot}" x2="${xEnd}" y2="${yBot}" class="wd-wire"/>`);
        } else if (prevLevel === '1') {
          parts.push(`<line x1="${xStart}" y1="${yTop}" x2="${xEnd}" y2="${yTop}" class="wd-wire"/>`);
        } else if (prevLevel === 'z') {
          parts.push(`<line x1="${xStart}" y1="${yMid}" x2="${xEnd}" y2="${yMid}" class="wd-z"/>`);
        } else if (prevLevel === 'x') {
          parts.push(`<rect x="${xStart}" y="${yTop}" width="${segW}" height="${yBot - yTop}" fill="url(#wd-hatch)" stroke="#94A3B8" stroke-width="1"/>`);
        } else if (prevLevel && DATA_START_CHARS.has(prevLevel)) {
          const st = DATA_STYLES[prevLevel] || DATA_STYLES['='];
          parts.push(
            `<rect x="${xStart}" y="${yTop}" width="${segW}" height="${yBot - yTop}" fill="${st.fill}"/>` +
            `<line x1="${xStart}" y1="${yTop}" x2="${xEnd}" y2="${yTop}" stroke="${st.stroke}" stroke-width="1.5"/>` +
            `<line x1="${xStart}" y1="${yBot}" x2="${xEnd}" y2="${yBot}" stroke="${st.stroke}" stroke-width="1.5"/>`
          );
        }
        breakCycles.push({ xCenter: xStart + slotW / 2, y0 });
        continue;
      }

      if (seg.type === '0' || seg.type === '1' || seg.type === 'z') {
        const yTarget = seg.type === '1' ? yTop : seg.type === '0' ? yBot : yMid;
        const cls = seg.type === 'z' ? 'wd-z' : 'wd-wire';
        if (prevLevel === '0' || prevLevel === '1' || prevLevel === 'z') {
          const yPrev = prevLevel === '1' ? yTop : prevLevel === '0' ? yBot : yMid;
          if (yPrev !== yTarget) {
            parts.push(
              `<polyline points="${xStart - slope},${yPrev} ${xStart + slope},${yTarget} ${xEnd},${yTarget}" class="${cls}"/>`
            );
          } else {
            parts.push(`<line x1="${xStart}" y1="${yTarget}" x2="${xEnd}" y2="${yTarget}" class="${cls}"/>`);
          }
        } else {
          parts.push(`<line x1="${xStart}" y1="${yTarget}" x2="${xEnd}" y2="${yTarget}" class="${cls}"/>`);
        }
        prevLevel = seg.type;
        continue;
      }

      if (seg.type === 'x') {
        const pts = `${xStart + slope},${yTop} ${xEnd - slope},${yTop} ${xEnd},${yMid} ${xEnd - slope},${yBot} ${xStart + slope},${yBot} ${xStart},${yMid}`;
        parts.push(`<polygon points="${pts}" fill="url(#wd-hatch)" stroke="#64748B" stroke-width="1.3"/>`);
        prevLevel = 'x';
        continue;
      }

      if (seg.type === 'p' || seg.type === 'P' || seg.type === 'n' || seg.type === 'N') {
        const isPos = seg.type === 'p' || seg.type === 'P';
        const withArrow = seg.type === 'P' || seg.type === 'N';
        for (let k = 0; k < seg.len; k++) {
          const cx0 = xStart + k * slotW;
          const cxMid = cx0 + slotW / 2;
          const cx1 = cx0 + slotW;
          if (isPos) {
            parts.push(
              `<polyline points="${cx0},${yBot} ${cx0},${yTop} ${cxMid},${yTop} ${cxMid},${yBot} ${cx1},${yBot}" class="wd-clk"/>`
            );
            if (withArrow) {
              parts.push(`<line x1="${cx0}" y1="${yBot - 2}" x2="${cx0}" y2="${yTop + 4}" stroke="#0F172A" stroke-width="1.5" marker-end="url(#wd-clk-up)"/>`);
            }
          } else {
            parts.push(
              `<polyline points="${cx0},${yTop} ${cx0},${yBot} ${cxMid},${yBot} ${cxMid},${yTop} ${cx1},${yTop}" class="wd-clk"/>`
            );
            if (withArrow) {
              parts.push(`<line x1="${cx0}" y1="${yTop + 2}" x2="${cx0}" y2="${yBot - 4}" stroke="#0F172A" stroke-width="1.5" marker-end="url(#wd-clk-dn)"/>`);
            }
          }
        }
        prevLevel = isPos ? '0' : '1';
        continue;
      }

      if (DATA_START_CHARS.has(seg.type)) {
        const st = DATA_STYLES[seg.type] || DATA_STYLES['='];
        const pad = 4;
        const leftPinch = seg.isContinuedAfterBreak ? 0 : pad;
        const pts = seg.isContinuedAfterBreak
          ? `${xStart},${yTop} ${xEnd - pad},${yTop} ${xEnd},${yMid} ${xEnd - pad},${yBot} ${xStart},${yBot}`
          : `${xStart + leftPinch},${yTop} ${xEnd - pad},${yTop} ${xEnd},${yMid} ${xEnd - pad},${yBot} ${xStart + leftPinch},${yBot} ${xStart},${yMid}`;

        parts.push(
          `<polygon points="${pts}" fill="${st.fill}" stroke="${st.stroke}" stroke-width="1.5" stroke-linejoin="round"/>`
        );

        if (seg.label !== null && seg.label !== undefined && seg.label !== '') {
          const { lines, fontSize } = layoutDataText(seg.label, segW, yBot - yTop);
          const tx = xStart + segW / 2;
          if (lines.length === 1) {
            parts.push(
              `<text x="${tx}" y="${yMid + fontSize * 0.35}" text-anchor="middle" style="font: 600 ${fontSize}px ${FONT_FAMILY}; fill: ${st.text};">${escapeXml(lines[0])}</text>`
            );
          } else if (lines.length >= 2) {
            const lineGap = fontSize + 2;
            const y1 = yMid - lineGap / 2 + fontSize * 0.32;
            const y2 = yMid + lineGap / 2 + fontSize * 0.32;
            parts.push(
              `<text x="${tx}" y="${y1}" text-anchor="middle" style="font: 600 ${fontSize}px ${FONT_FAMILY}; fill: ${st.text};">${escapeXml(lines[0])}</text>` +
              `<text x="${tx}" y="${y2}" text-anchor="middle" style="font: 600 ${fontSize}px ${FONT_FAMILY}; fill: ${st.text};">${escapeXml(lines[1])}</text>`
            );
          }
        }
        prevLevel = seg.type;
      }
    }

    // 绘制 `|` 省略断层波浪符（覆盖在波形之上）
    for (const brk of breakCycles) {
      const xc = brk.xCenter;
      const yt = y0 + 4;
      const yb = y0 + rowH - 4;
      const ym = y0 + waveMid;
      // 两条平行波浪折线之间填充白色隔断
      const leftCurve = `M ${xc - 4.5} ${yt} Q ${xc - 8.5} ${(yt + ym) / 2} ${xc - 4.5} ${ym} Q ${xc - 0.5} ${(ym + yb) / 2} ${xc - 4.5} ${yb}`;
      const rightCurve = `M ${xc + 2.5} ${yt} Q ${xc - 1.5} ${(yt + ym) / 2} ${xc + 2.5} ${ym} Q ${xc + 6.5} ${(ym + yb) / 2} ${xc + 2.5} ${yb}`;
      const gapRibbon = `M ${xc - 4.5} ${yt} Q ${xc - 8.5} ${(yt + ym) / 2} ${xc - 4.5} ${ym} Q ${xc - 0.5} ${(ym + yb) / 2} ${xc - 4.5} ${yb} L ${xc + 2.5} ${yb} Q ${xc + 6.5} ${(ym + yb) / 2} ${xc + 2.5} ${ym} Q ${xc - 1.5} ${(yt + ym) / 2} ${xc + 2.5} ${yt} Z`;
      parts.push(`<path d="${gapRibbon}" fill="#FFFFFF"/>`);
      parts.push(`<path d="${leftCurve}" fill="none" stroke="#475569" stroke-width="1.4"/>`);
      parts.push(`<path d="${rightCurve}" fill="none" stroke="#475569" stroke-width="1.4"/>`);
    }
  }

  // 绘制因果边 edge 标注
  for (const e of edges) {
    const x1 = waveX0 + e.from.cycle * slotW + slotW / 2;
    const y1 = rowY[e.from.row] + waveMid;
    const x2 = waveX0 + e.to.cycle * slotW + slotW / 2;
    const y2 = rowY[e.to.row] + waveMid;

    // 轻微弧度避免完全遮挡水平波形
    const mx = (x1 + x2) / 2;
    const my = (y1 + y2) / 2;
    const cx = mx + (y1 === y2 ? 0 : (x1 < x2 ? 12 : -12));
    const cy = my + (y1 === y2 ? -18 : (y1 < y2 ? -10 : 10));

    const dashAttr = e.dashed ? ' stroke-dasharray="4,3"' : '';
    const mEnd = e.rightArrow ? ' marker-end="url(#wd-arrow-end)"' : '';
    const mStart = e.leftArrow ? ' marker-start="url(#wd-arrow-end)"' : '';
    parts.push(
      `<path d="M ${x1} ${y1} Q ${cx} ${cy} ${x2} ${y2}" fill="none" stroke="#DC2626" stroke-width="1.4"${dashAttr}${mStart}${mEnd}/>`
    );

    if (e.text) {
      const rawLx = (x1 + 2 * cx + x2) / 4;
      const ly = (y1 + 2 * cy + y2) / 4;
      const tw = estimateTextWidth(e.text, 10.5) + 10;
      const lx = Math.max(waveX0 + tw / 2 + 4, Math.min(totalW - rightPad - tw / 2, rawLx));
      parts.push(
        `<rect x="${lx - tw / 2}" y="${ly - 9}" width="${tw}" height="16" rx="3" fill="#FFFFFF" fill-opacity="0.92" stroke="#FCA5A5" stroke-width="0.8"/>` +
        `<text x="${lx}" y="${ly + 3}" text-anchor="middle" class="wd-edge">${escapeXml(e.text)}</text>`
      );
    }
  }

  // 底部说明文字
  if (footLines.length > 0) {
    parts.push(`<line x1="${leftPad}" y1="${waveAreaBottom + 4}" x2="${totalW - rightPad}" y2="${waveAreaBottom + 4}" stroke="#E2E8F0" stroke-width="1"/>`);
    for (let i = 0; i < footLines.length; i++) {
      const fy = waveAreaBottom + 20 + i * 18;
      parts.push(`<text x="${leftPad}" y="${fy}" class="wd-foot">${escapeXml(footLines[i])}</text>`);
    }
  }

  parts.push('</svg>');
  return {
    svg: parts.join('\n'),
    signalCount: rows.filter((r) => !r.isSpacer).length,
    cycles: maxCycles,
    width: totalW,
    height: totalH,
  };
}

function main() {
  if (!fs.existsSync(JSON_DIR)) {
    console.error(`错误: 目录不存在: ${JSON_DIR}`);
    process.exit(1);
  }
  fs.mkdirSync(SVG_DIR, { recursive: true });

  const files = fs.readdirSync(JSON_DIR)
    .filter((f) => f.endsWith('.json'))
    .sort();

  if (files.length === 0) {
    console.error(`错误: ${JSON_DIR} 下没有找到 .json 文件`);
    process.exit(1);
  }

  console.log(`开始校验与渲染 ${files.length} 个 WaveDrom JSON 文件...\n`);
  const summary = [];

  for (const file of files) {
    const jsonPath = path.join(JSON_DIR, file);
    const raw = fs.readFileSync(jsonPath, 'utf8');
    let obj;
    try {
      obj = JSON.parse(raw);
    } catch (err) {
      console.error(`JSON 解析失败 [${file}]: ${err.message}`);
      process.exit(1);
    }

    const res = renderWaveDromSvg(obj, file);
    if (!res.svg.startsWith('<svg ') || !res.svg.endsWith('</svg>')) {
      console.error(`SVG 校验失败 [${file}]: 非法根节点`);
      process.exit(1);
    }

    const svgName = file.replace(/\.json$/i, '.svg');
    const svgPath = path.join(SVG_DIR, svgName);
    fs.writeFileSync(svgPath, res.svg, 'utf8');

    summary.push({
      file,
      svgName,
      signalCount: res.signalCount,
      cycles: res.cycles,
      size: `${res.width}x${res.height}`,
    });
  }

  for (const s of summary) {
    console.log(`  [OK] ${s.file.padEnd(32)} -> ${s.svgName.padEnd(31)} | 信号: ${String(s.signalCount).padStart(2)} | 拍数: ${String(s.cycles).padStart(2)} | 尺寸: ${s.size}`);
  }
  console.log(`\n全部 ${summary.length} 张 WaveDrom JSON/SVG 校验并生成完成！`);
}

main();
