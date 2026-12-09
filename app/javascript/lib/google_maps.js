// Loads the Maps JavaScript API once for the whole page, when the first map is shown.
//   await loadGoogleMaps(key)
//   const { Map } = await google.maps.importLibrary("maps")
let loading

export function loadGoogleMaps(key) {
  if (window.google?.maps?.importLibrary) return Promise.resolve()

  loading ||= new Promise((resolve, reject) => {
    const callback = "__aidonowGoogleMapsReady"
    window[callback] = () => { delete window[callback]; resolve() }
    const script = document.createElement("script")
    script.src = "https://maps.googleapis.com/maps/api/js" +
      `?key=${encodeURIComponent(key)}&v=weekly&loading=async&callback=${callback}`
    script.async = true
    script.onerror = () => { loading = null; reject(new Error("Google Maps couldn't load")) }
    document.head.appendChild(script)
  })
  return loading
}
