import { Controller } from "@hotwired/stimulus"
import Swiper from "swiper/bundle"

// Connects to data-controller="slider"
export default class extends Controller {
  static values = {
    options: Object
  }

  // Pas de surcharge d'`initialize()` : c'est une étape du cycle de vie Stimulus (appelée une fois).
  connect() {
    this.build()
  }

  disconnect() {
    this.destroy()
  }

  build() {
    if (this.slider) return

    const defaultOptions = {
      loop: true,
      slidesPerView: 1,
      spaceBetween: 16,
      navigation: {
        nextEl: this.element.querySelector(".swiper-button-next"),
        prevEl: this.element.querySelector(".swiper-button-prev")
      },
      breakpoints: {
        768: { slidesPerView: 2 },
        1280: { slidesPerView: 3 }
      }
    }

    const options = Object.assign({}, defaultOptions, this.optionsValue || {})

    if (options.pagination?.el && typeof options.pagination.el === "string") {
      const paginationEl = this.element.querySelector(options.pagination.el)
      if (paginationEl) {
        options.pagination = { ...options.pagination, el: paginationEl }
      }
    }

    const slideCount = this.element.querySelectorAll(".swiper-slide").length
    const breakpointValues = Object.values(options.breakpoints || {}).map(cfg => cfg.slidesPerView || options.slidesPerView)
    const maxSlidesPerView = Math.max(options.slidesPerView || 1, ...breakpointValues, 1)

    if (slideCount <= maxSlidesPerView) {
      options.loop = false
      options.slidesPerView = Math.min(options.slidesPerView || 1, slideCount || 1)
      if (options.breakpoints) {
        Object.keys(options.breakpoints).forEach(breakpoint => {
          options.breakpoints[breakpoint].slidesPerView = Math.min(options.breakpoints[breakpoint].slidesPerView || 1, slideCount || 1)
        })
      }
    }

    options.allowTouchMove = slideCount > 1

    this.slider = new Swiper(this.element, options)
  }

  destroy() {
    if (this.slider) {
      this.slider.destroy(true, true)
      this.slider = null
    }
  }
}
