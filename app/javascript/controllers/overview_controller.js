import { Controller } from "@hotwired/stimulus"

// Browsers can tab through each display: contents column as a group.
// Keep the same live sections in reading order when the columns stack.
export default class extends Controller {
  static targets = ["schedule", "later", "register", "bulletin", "attention", "records"]

  connect() {
    this.narrow = matchMedia("(width < 56rem)")
    this.phone = matchMedia("(width < 40rem)")
    this.narrow.addEventListener("change", this.arrange)
    this.phone.addEventListener("change", this.arrange)
    this.arrange()
  }

  disconnect() {
    this.narrow.removeEventListener("change", this.arrange)
    this.phone.removeEventListener("change", this.arrange)
  }

  arrange = () => {
    const { scheduleTarget: schedule, bulletinTarget: bulletin, attentionTarget: attention } = this
    if (this.narrow.matches) {
      if (this.phone.matches && this.hasLaterTarget) {
        this.laterTarget.before(bulletin)
      } else {
        schedule.after(bulletin)
      }
      if (attention.querySelector("ul")) {
        schedule.before(attention)
      } else {
        this.registerTarget.before(attention)
      }
    } else {
      this.recordsTarget.before(bulletin, attention)
    }
  }
}
