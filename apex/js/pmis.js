/* ============================================================================
   PMIS - client-side helpers (APEX 24.2 / jQuery + apex.* APIs)
   Upload via Shared Components > Static Application Files as js/pmis.js and
   reference with #APP_FILES#js/pmis#MIN# in User Interface > JavaScript > File URLs.
   All functionality is namespaced under window.pmis.
   ============================================================================ */
var pmis = (function ($) {
  "use strict";

  /* ---- helpers ---------------------------------------------------------- */
  function ragClass(rag) {
    switch ((rag || "").toUpperCase()) {
      case "GREEN": return "pmis-badge--green";
      case "AMBER": return "pmis-badge--amber";
      case "RED":   return "pmis-badge--red";
      default:      return "pmis-badge--grey";
    }
  }

  /* Render a RAG badge into every element matching selector using its data-rag. */
  function renderRagBadges(selector) {
    $(selector || ".pmis-rag").each(function () {
      var rag = $(this).data("rag");
      $(this).addClass("pmis-badge " + ragClass(rag)).text(rag);
    });
  }

  /* ---- Notification centre --------------------------------------------- */
  /* Polls unread count via an APEX Application Process 'GET_UNREAD_COUNT'
     and updates the bell badge. Call pmis.startNotificationPoller(30). */
  function refreshUnread() {
    apex.server.process(
      "GET_UNREAD_COUNT",
      {},
      {
        dataType: "json",
        success: function (data) {
          var n = (data && data.count) || 0;
          var $badge = $("#pmis-notif-badge");
          if (n > 0) { $badge.text(n).show(); } else { $badge.hide(); }
        }
      }
    );
  }

  function startNotificationPoller(seconds) {
    refreshUnread();
    window.setInterval(refreshUnread, (seconds || 30) * 1000);
  }

  function markRead(notificationId, refreshRegionId) {
    apex.server.process(
      "MARK_NOTIFICATION_READ",
      { x01: notificationId },
      {
        success: function () {
          refreshUnread();
          if (refreshRegionId) { apex.region(refreshRegionId).refresh(); }
        }
      }
    );
  }

  /* ---- Lightweight Gantt ------------------------------------------------ */
  /* Renders a Gantt table from an array of task rows. Expected row shape:
     { id, name, start, finish, base_start, base_finish, pct, milestone, late }
     dates are ISO 'YYYY-MM-DD'. Container is a jQuery selector. */
  function renderGantt(selector, tasks, opts) {
    opts = opts || {};
    var el = $(selector);
    if (!el.length || !tasks || !tasks.length) {
      el.html('<p class="u-textMuted">No schedule data yet.</p>');
      return;
    }
    var toDate = function (s) { return s ? new Date(s + "T00:00:00") : null; };
    var min = null, max = null;
    tasks.forEach(function (t) {
      var s = toDate(t.start), f = toDate(t.finish);
      if (s && (!min || s < min)) min = s;
      if (f && (!max || f > max)) max = f;
    });
    if (!min || !max) { el.html('<p class="u-textMuted">Tasks missing dates.</p>'); return; }

    var dayMs = 86400000;
    var totalDays = Math.max(1, Math.round((max - min) / dayMs) + 1);
    var colW = opts.colWidth || 16;

    var html = '<div class="pmis-gantt"><table><thead><tr>';
    html += '<th class="pmis-gantt__name">Task</th>';
    for (var d = 0; d < totalDays; d++) {
      var day = new Date(min.getTime() + d * dayMs);
      var wknd = (day.getDay() === 0 || day.getDay() === 6) ? " pmis-gantt__weekend" : "";
      html += '<th class="' + wknd.trim() + '" style="min-width:' + colW +
              'px;font-size:9px">' + day.getDate() + '</th>';
    }
    html += '</tr></thead><tbody>';

    tasks.forEach(function (t) {
      html += '<tr><td class="pmis-gantt__name">' +
              apex.util.escapeHTML(t.name || "") + '</td>';
      var s = toDate(t.start), f = toDate(t.finish);
      var startIdx = s ? Math.round((s - min) / dayMs) : 0;
      var span = (s && f) ? Math.max(1, Math.round((f - s) / dayMs) + 1) : 1;
      for (var c = 0; c < totalDays; c++) {
        html += '<td class="pmis-gantt__cell">';
        if (c === startIdx) {
          if (t.milestone === "Y") {
            html += '<span class="pmis-gantt__milestone" title="' +
                    apex.util.escapeHTML(t.name) + '"></span>';
          } else {
            var cls = "pmis-gantt__bar";
            if (t.late === "Y") cls += " pmis-gantt__bar--late";
            else if (Number(t.pct) >= 100) cls += " pmis-gantt__bar--done";
            var w = span * colW - 4;
            html += '<span class="' + cls + '" style="left:2px;width:' + w +
                    'px" title="' + apex.util.escapeHTML(t.name) + ' (' +
                    (t.pct || 0) + '%)"></span>';
          }
        }
        html += '</td>';
      }
      html += '</tr>';
    });
    html += '</tbody></table></div>';
    el.html(html);
  }

  /* ---- Confirm helper for workflow buttons ------------------------------ */
  function confirmAction(message, callback) {
    apex.message.confirm(message, function (ok) { if (ok) callback(); });
  }

  return {
    renderRagBadges: renderRagBadges,
    startNotificationPoller: startNotificationPoller,
    refreshUnread: refreshUnread,
    markRead: markRead,
    renderGantt: renderGantt,
    confirmAction: confirmAction
  };
})(apex.jQuery);
