/**
 * Live-preview Markdown table column resizing.
 *
 * A table is in one of two states:
 *
 * - Auto (every table nobody has dragged): no class, no inline width and no
 *   <col> widths, so the theme and export.css lay it out and it fits the pane.
 * - Sized (a table with at least one dragged column): the
 *   macdown-table-sized class, a pixel width on every <col>, and an inline
 *   table width equal to their sum. Fixed table layout then honours each
 *   column's width, so a column can be dragged narrower than its content.
 *
 * A table enters the sized state on the first mouse movement of a drag:
 * every column is frozen at its current auto-layout width and the dragged
 * one follows the mouse. Double-clicking a handle forgets that column's
 * width; once no column of a table has a dragged width it returns to auto.
 *
 * Widths are ephemeral: only dragged columns are kept, in this script's
 * in-memory sessionWidths map, never written back to the document or
 * persisted to disk. They survive incremental preview updates (typing)
 * because the preview's JS context persists across DOM replacement, but
 * reset on a full preview reload. Undragged columns are re-measured on every
 * update. This script only runs in the editor preview; exports do not
 * include it.
 */
(function () {
  var MIN_WIDTH = 48;
  var SIZED_CLASS = 'macdown-table-sized';
  var resizing = null;
  var sessionWidths = {};

  function headerText(table) {
    var cells = table.querySelectorAll('thead th');
    if (!cells.length) {
      cells = table.querySelectorAll('tr:first-child th, tr:first-child td');
    }
    var parts = [];
    for (var i = 0; i < cells.length; i++) {
      parts.push((cells[i].textContent || '').replace(/\s+/g, ' ').trim());
    }
    return parts.join('|');
  }

  function hashString(value) {
    var hash = 2166136261;
    for (var i = 0; i < value.length; i++) {
      hash ^= value.charCodeAt(i);
      hash += (hash << 1) + (hash << 4) + (hash << 7) + (hash << 8) + (hash << 24);
    }
    return (hash >>> 0).toString(16);
  }

  function tableKey(table, index) {
    return index + ':' + hashString(headerText(table));
  }

  function ensureColgroup(table, columnCount) {
    var colgroup = table.querySelector('colgroup');
    if (!colgroup) {
      colgroup = document.createElement('colgroup');
      table.insertBefore(colgroup, table.firstChild);
    }
    while (colgroup.children.length < columnCount) {
      colgroup.appendChild(document.createElement('col'));
    }
    while (colgroup.children.length > columnCount) {
      colgroup.removeChild(colgroup.lastChild);
    }
    return colgroup;
  }

  function setColumnWidth(col, width) {
    col.style.width = Math.max(MIN_WIDTH, Math.round(width)) + 'px';
  }

  function headerCells(table) {
    var cells = table.querySelectorAll('thead th');
    if (cells.length) {
      return cells;
    }
    return table.querySelectorAll('tr:first-child th, tr:first-child td');
  }

  // The longest of the header cells and each row's cells. A hand-written
  // table can have rows wider than its header; every grid column needs a
  // <col>. The header list is the first candidate, so there are never
  // fewer <col>s than resize handles.
  function widestCells(table) {
    var widest = headerCells(table);
    for (var i = 0; i < table.rows.length; i++) {
      if (table.rows[i].cells.length > widest.length) {
        widest = table.rows[i].cells;
      }
    }
    return widest;
  }

  // Table width = sum of the <col> widths, so fixed layout gives every
  // column exactly its declared width.
  function syncTableWidth(table, colgroup) {
    var total = 0;
    for (var i = 0; i < colgroup.children.length; i++) {
      total += parseFloat(colgroup.children[i].style.width) || 0;
    }
    table.style.width = total + 'px';
  }

  // Sets every column to `saved[i]` when present, otherwise to its
  // auto-layout width as measured from the widest row, and enters the
  // sized state. The caller must have reset the table to auto first.
  // A table that is not laid out measures 0 wide; those columns get
  // MIN_WIDTH rather than collapsing.
  function freezeLayout(table, colgroup, saved) {
    var cells = widestCells(table);
    var widths = [];
    for (var i = 0; i < cells.length; i++) {
      widths.push(cells[i].getBoundingClientRect().width);
    }
    for (var j = 0; j < widths.length; j++) {
      var savedWidth = saved ? saved[String(j)] : undefined;
      if (savedWidth !== undefined && savedWidth !== null) {
        setColumnWidth(colgroup.children[j], savedWidth);
      } else {
        colgroup.children[j].style.width = (widths[j] || MIN_WIDTH) + 'px';
      }
    }
    table.classList.add(SIZED_CLASS);
    syncTableWidth(table, colgroup);
  }

  // Puts the table in auto state, then in sized state if it has dragged
  // widths.
  function applyLayout(table, colgroup, saved) {
    table.classList.remove(SIZED_CLASS);
    table.style.width = '';
    for (var i = 0; i < colgroup.children.length; i++) {
      colgroup.children[i].style.width = '';
    }
    if (saved && Object.keys(saved).length) {
      freezeLayout(table, colgroup, saved);
    }
  }

  function teardownHandles(table) {
    var oldHandles = table.querySelectorAll('.macdown-table-resize-handle');
    for (var i = 0; i < oldHandles.length; i++) {
      oldHandles[i].parentNode.removeChild(oldHandles[i]);
    }
    var oldCells = table.querySelectorAll('.macdown-table-resizable');
    for (var j = 0; j < oldCells.length; j++) {
      oldCells[j].classList.remove('macdown-table-resizable');
    }
  }

  function initTable(table, index) {
    var cells = headerCells(table);
    if (!cells.length) {
      return;
    }

    teardownHandles(table);

    var key = tableKey(table, index);
    table.setAttribute('data-macdown-table-key', key);

    var colgroup = ensureColgroup(table, widestCells(table).length);

    for (var column = 0; column < cells.length; column++) {
      (function (cell, columnIndex) {
        cell.classList.add('macdown-table-resizable');
        var handle = document.createElement('span');
        handle.className = 'macdown-table-resize-handle';
        handle.setAttribute('role', 'separator');
        handle.setAttribute('aria-orientation', 'vertical');
        handle.setAttribute('title', 'Resize column');

        handle.addEventListener('mousedown', function (event) {
          event.preventDefault();
          event.stopPropagation();
          resizing = {
            table: table,
            colgroup: colgroup,
            key: key,
            column: columnIndex,
            startX: event.clientX,
            startWidth: null
          };
          document.documentElement.classList.add('macdown-table-resizing');
        });

        handle.addEventListener('dblclick', function (event) {
          event.preventDefault();
          event.stopPropagation();
          var tableWidths = sessionWidths[key];
          if (tableWidths) {
            delete tableWidths[String(columnIndex)];
            if (!Object.keys(tableWidths).length) {
              delete sessionWidths[key];
            }
          }
          applyLayout(table, colgroup, sessionWidths[key]);
        });

        cell.appendChild(handle);
      })(cells[column], column);
    }

    // After the handles: measured widths include the handle padding.
    applyLayout(table, colgroup, sessionWidths[key]);
  }

  document.addEventListener('mousemove', function (event) {
    if (!resizing) {
      return;
    }
    var dx = event.clientX - resizing.startX;
    if (resizing.startWidth === null) {
      if (!dx) {
        return;
      }
      if (!resizing.table.classList.contains(SIZED_CLASS)) {
        freezeLayout(resizing.table, resizing.colgroup);
      }
      resizing.startWidth =
        parseFloat(resizing.colgroup.children[resizing.column].style.width);
    }
    setColumnWidth(resizing.colgroup.children[resizing.column],
                   resizing.startWidth + dx);
    syncTableWidth(resizing.table, resizing.colgroup);
  });

  document.addEventListener('mouseup', function () {
    if (!resizing) {
      return;
    }
    if (resizing.startWidth !== null) {
      var width = parseFloat(resizing.colgroup.children[resizing.column].style.width);
      if (isFinite(width)) {
        var tableWidths = sessionWidths[resizing.key];
        if (!tableWidths) {
          tableWidths = {};
          sessionWidths[resizing.key] = tableWidths;
        }
        tableWidths[String(resizing.column)] = width;
      }
    }
    resizing = null;
    document.documentElement.classList.remove('macdown-table-resizing');
  });

  window.macdownInitTableResize = function () {
    var tables = document.querySelectorAll('table');
    for (var i = 0; i < tables.length; i++) {
      initTable(tables[i], i);
    }
  };

  window.macdownInitTableResize();
})();
