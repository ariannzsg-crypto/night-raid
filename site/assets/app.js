(function () {
  "use strict";

  // mobile navigation
  var toggle = document.getElementById("navToggle");
  var nav = document.getElementById("mainNav");
  if (toggle && nav) {
    toggle.addEventListener("click", function () {
      var open = nav.classList.toggle("open");
      toggle.setAttribute("aria-expanded", open ? "true" : "false");
    });
    nav.querySelectorAll("a").forEach(function (a) {
      a.addEventListener("click", function () {
        nav.classList.remove("open");
        toggle.setAttribute("aria-expanded", "false");
      });
    });
  }

  // header shadow after scroll
  var header = document.querySelector(".site-header");
  function onScroll() {
    if (header) header.classList.toggle("scrolled", window.scrollY > 12);
  }
  window.addEventListener("scroll", onScroll, { passive: true });
  onScroll();

  // reveal sections on scroll
  var revealEls = document.querySelectorAll(".reveal");
  if ("IntersectionObserver" in window) {
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          entry.target.classList.add("in");
          io.unobserve(entry.target);
        }
      });
    }, { threshold: 0.12 });
    revealEls.forEach(function (el) { io.observe(el); });
  } else {
    revealEls.forEach(function (el) { el.classList.add("in"); });
  }

  // lightbox for gallery images
  var dlg = document.getElementById("lightbox");
  var dlgImg = document.getElementById("lightboxImg");
  var dlgCap = document.getElementById("lightboxCap");
  if (dlg && dlg.showModal) {
    document.querySelectorAll(".g-item").forEach(function (fig) {
      fig.addEventListener("click", function () {
        var img = fig.querySelector("img");
        var cap = fig.querySelector("figcaption");
        if (!img) return;
        dlgImg.src = img.currentSrc || img.src;
        dlgImg.alt = img.alt;
        dlgCap.textContent = cap ? cap.textContent : "";
        dlg.showModal();
      });
    });
    dlg.addEventListener("click", function (e) {
      if (e.target === dlg) dlg.close();
    });
  }
})();
