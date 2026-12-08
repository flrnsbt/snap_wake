{{flutter_js}}
{{flutter_build_config}}

window.addEventListener("load", async function (ev) {
  let buildNumber = null;
  try {
    const versionResponse = await fetch("/version.json?ts=" + Date.now());
    if (versionResponse.ok) {
      const versionJson = await versionResponse.json();
      buildNumber = versionJson["build_number"];
    } else {
      console.warn("Could not fetch version.json:", versionResponse.status);
    }
  } catch (e) {
    console.warn("Error fetching version.json:", e);
  }

  _flutter.loader.load({
    serviceWorkerSettings: {
      timeoutMillis: 40000,
      serviceWorkerUrl:
        "flutter_service_worker.js?version_worker=" + buildNumber,
      serviceWorkerVersion: buildNumber,
    },
  });
});
