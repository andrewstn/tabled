import { Controller } from "@hotwired/stimulus"

// The server already blocks writes. Keep form previews, GET filters and
// clipboard controls available. The sign-out form lives outside main.
export default class extends Controller {
  connect() {
    for (const form of this.element.querySelectorAll("form[method=post]")) {
      for (const control of form.elements) {
        if (control.type !== "submit") continue

        control.disabled = true
        control.setAttribute("aria-describedby", "demo-note")
        control.title = "Unavailable in the read-only demo"
      }
    }
  }
}
