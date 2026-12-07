// デモでは、カートに入れる・送るをしない（押すと知らせるだけ）
(function () {
  "use strict";
  var t;
  function toast(msg) {
    var el = document.querySelector(".demo-toast");
    if (!el) { el = document.createElement("div"); el.className = "demo-toast"; el.setAttribute("role", "status"); document.body.appendChild(el); }
    el.textContent = msg;
    clearTimeout(t);
    t = setTimeout(function () { el.remove(); }, 2500);
  }
  document.addEventListener("submit", function (e) { e.preventDefault(); toast("デモなので、カートには入れません（見本・架空のストア）"); });
})();
