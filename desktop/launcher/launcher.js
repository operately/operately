const form = document.querySelector("form");
const address = document.querySelector("#address");
const button = document.querySelector("button");
const error = document.querySelector("[role=alert]");

address.value = localStorage.getItem("instance") || address.value;
form.addEventListener("submit", async (event) => {
  event.preventDefault();
  button.disabled = true;
  error.hidden = true;
  try {
    await window.__TAURI__.core.invoke("connect", { address: address.value });
    localStorage.setItem("instance", address.value);
  } catch (reason) {
    error.textContent = reason === "invalid_url" ? error.dataset.invalid : error.dataset.error;
    error.hidden = false;
  } finally {
    button.disabled = false;
  }
});
