#!/usr/bin/env node
/*
 * Decode YashanDB AWR HTML reports whose table body values are base64 encoded
 * inside the JavaScript contentList object.
 *
 * Usage:
 *   node scripts/decode-awr-html.js <awr.html> [output.md]
 */

const fs = require('fs');
const path = require('path');

function usage() {
  console.error('Usage: node decode-awr-html.js <awr.html> [output.md]');
}

function decodeValue(value) {
  if (Array.isArray(value)) {
    return value.map(decodeValue);
  }

  if (value && typeof value === 'object') {
    const result = {};
    for (const [key, item] of Object.entries(value)) {
      result[key] = decodeValue(item);
    }
    return result;
  }

  if (typeof value !== 'string' || value.length === 0) {
    return value;
  }

  try {
    return Buffer.from(value, 'base64').toString('utf8');
  } catch {
    return value;
  }
}

function extractContentList(html) {
  const match = html.match(/const contentList = ([\s\S]*?);\s*generateContentItem\(\)/);
  if (!match) {
    throw new Error('Cannot find JavaScript contentList object in AWR HTML.');
  }

  return Function(`"use strict"; return (${match[1]});`)();
}

function normalizeCell(value) {
  if (value === null || value === undefined) {
    return '';
  }

  if (typeof value === 'object') {
    return value.text || value.href || JSON.stringify(value);
  }

  return String(value)
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '\n')
    .trim();
}

function escapeMarkdownCell(value) {
  return normalizeCell(value)
    .replace(/\|/g, '\\|')
    .replace(/\n/g, '<br>');
}

function tableToMarkdown(table) {
  const header = table.header || [];
  const body = decodeValue(table.body || []);
  const columnCount = Math.max(header.length, ...body.map((row) => row.length));
  const normalizedHeader = [];

  for (let i = 0; i < columnCount; i += 1) {
    normalizedHeader.push(escapeMarkdownCell(header[i] || `Column ${i + 1}`));
  }

  const lines = [];
  lines.push(`| ${normalizedHeader.join(' | ')} |`);
  lines.push(`| ${normalizedHeader.map(() => '---').join(' | ')} |`);

  for (const row of body) {
    const cells = [];
    for (let i = 0; i < columnCount; i += 1) {
      cells.push(escapeMarkdownCell(row[i] || ''));
    }
    lines.push(`| ${cells.join(' | ')} |`);
  }

  return lines.join('\n');
}

function renderContentItem(item) {
  const lines = [];

  if (item.title) {
    lines.push(`### ${item.title}`);
    lines.push('');
  }

  if (item.ulText) {
    for (const text of item.ulText) {
      lines.push(`- ${normalizeCell(text)}`);
    }
    lines.push('');
  }

  if (item.text) {
    lines.push(normalizeCell(item.text));
    lines.push('');
  }

  const table = item.table || item.foldTable;
  if (table) {
    lines.push(tableToMarkdown(table));
    lines.push('');
  }

  if (item.titleText) {
    for (const block of item.titleText) {
      if (block.header) {
        lines.push(`#### ${normalizeCell(block.header)}`);
      }
      for (const text of block.body || []) {
        lines.push(`- ${normalizeCell(text)}`);
      }
      lines.push('');
    }
  }

  return lines.join('\n');
}

function renderMarkdown(contentList, sourceFile) {
  const lines = [];
  lines.push('# Decoded YashanDB AWR Report');
  lines.push('');
  lines.push(`Source: ${sourceFile}`);
  lines.push('');

  for (const [sectionName, items] of Object.entries(contentList)) {
    lines.push(`## ${sectionName}`);
    lines.push('');

    for (const item of items) {
      lines.push(renderContentItem(item));
    }
  }

  return `${lines.join('\n').replace(/\n{3,}/g, '\n\n')}\n`;
}

function main() {
  const input = process.argv[2];
  const output = process.argv[3];

  if (!input) {
    usage();
    process.exit(1);
  }

  const inputPath = path.resolve(input);
  const html = fs.readFileSync(inputPath, 'utf8');
  const contentList = extractContentList(html);
  const markdown = renderMarkdown(contentList, inputPath);

  if (output) {
    fs.writeFileSync(path.resolve(output), markdown, 'utf8');
  } else {
    process.stdout.write(markdown);
  }
}

main();
