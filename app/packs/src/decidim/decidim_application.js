// This file is compiled inside Decidim core pack. Code can be added here and will be executed
// as part of that pack

import { Controller } from "@hotwired/stimulus";

class PanamaConectaAutoSubmitController extends Controller {
  connect() {
    this.element.requestSubmit();
  }
}

window.Stimulus.register(
  "panama-conecta-auto-submit",
  PanamaConectaAutoSubmitController
);

class SubmitOnChangeController extends Controller {
  submit() {
    this.element.requestSubmit();
  }
}

window.Stimulus.register("submit-on-change", SubmitOnChangeController);

// Load images
require.context("../../images", true);
