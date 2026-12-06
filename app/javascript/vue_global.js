// Provisório até a T45: o editor de prompts (prompts/_vue_app.html.erb) ainda é um script inline
// que lê o global `Vue`. O Vue vem de vendor/javascript, com versão fixa, e fica exposto aqui.
import * as Vue from "vue"

window.Vue = Vue
