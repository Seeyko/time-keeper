(() => {
  const sky = document.querySelector(".sky");
  let seed = 7;
  const next = () => {
    seed = (seed * 16807) % 2147483647;
    return seed / 2147483647;
  };
  for (let i = 0; i < 70; i++) {
    const star = document.createElement("i");
    star.style.left = `${next() * 100}%`;
    star.style.top = `${next() * 100}%`;
    star.style.opacity = (0.15 + next() * 0.45).toFixed(2);
    sky.appendChild(star);
  }
})();
