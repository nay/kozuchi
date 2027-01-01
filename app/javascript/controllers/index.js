import { application } from "./application"

import AccountSelectorController from "./account_selector_controller"
application.register("account-selector", AccountSelectorController)

import CalendarController from "./calendar_controller"
application.register("calendar", CalendarController)

import DealDateController from "./deal_date_controller"
application.register("deal-date", DealDateController)

import PasskeyLoginController from "./passkey_login_controller"
application.register("passkey-login", PasskeyLoginController)

import PasskeyRegistrationController from "./passkey_registration_controller"
application.register("passkey-registration", PasskeyRegistrationController)

import PasskeySignalController from "./passkey_signal_controller"
application.register("passkey-signal", PasskeySignalController)
