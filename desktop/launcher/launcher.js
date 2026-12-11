const picker = document.querySelector("main");
const cloud = document.querySelector("#cloud");
const custom = document.querySelector("details");
const form = document.querySelector("form");
const address = document.querySelector("#address");
const submit = form.querySelector("button");
const error = document.querySelector("[role=alert]");
const cloudAddress = "https://app.operately.com";
const savedAddress = localStorage.getItem("instance");

async function connect(instance) {
  if (cloud.disabled) return;
  cloud.disabled = submit.disabled = true;
  error.hidden = true;
  try {
    await window.__TAURI__.core.invoke("connect", { address: instance });
    localStorage.setItem("instance", instance);
    await window.__TAURI__.window.getCurrentWindow().close();
  } catch (reason) {
    picker.hidden = false;
    custom.open = instance !== cloudAddress;
    error.textContent = reason === "invalid_url" ? error.dataset.invalid : error.dataset.error;
    error.hidden = false;
  } finally {
    cloud.disabled = submit.disabled = false;
  }
}

cloud.addEventListener("click", () => connect(cloudAddress));
form.addEventListener("submit", (event) => {
  event.preventDefault();
  connect(address.value.trim());
});

function showLinkApproval(instance) {
  error.hidden = true;
  picker.hidden = false;
  custom.open = true;
  address.value = instance;
  address.focus();
}

async function start() {
  let receivedLink = false;
  await window.__TAURI__.event.listen("desktop-link-approval-requested", ({ payload: instance }) => {
    receivedLink = true;
    showLinkApproval(instance);
  });

  const pending = await window.__TAURI__.core.invoke("pending_link_instance");
  if (receivedLink) return;
  if (pending && (!savedAddress || new URL(pending).origin !== new URL(savedAddress).origin)) {
    showLinkApproval(pending);
    return;
  }

  if (savedAddress && savedAddress !== cloudAddress) address.value = savedAddress;
  if (savedAddress && !new URLSearchParams(location.search).has("choose-instance")) {
    connect(savedAddress);
  } else {
    picker.hidden = false;
    cloud.focus();
  }
}

start();
