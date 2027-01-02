# Focus Plus

La suscripción de Focus. La agenda, las tareas, los avisos y las ayudas son gratis siempre; Plus da más conversación y más encargos.
**Está apagada**: nadie la ve y los límites de todos son los de antes. Prenderla es decisión del dueño.

## Qué da

| | Mensajes al día | Encargos al mes |
|---|---|---|
| Gratis, cuando Plus esté en venta | 10 | 3 |
| Plus | 50 | 30 |

Los números viven en `LIMITS` y `FREE_ON_SALE` (`api/_lib/usageLimits.js`); la app y la guía los leen de ahí, no los repiten. Quien ya tenía
su cuenta antes de la venta conserva Plus sin pagar. El gasto de una persona con Plus sigue dentro de los topes de
`api/_lib/novaAdmission.js`: **antes de vender hay que revisarlos con el dueño**, porque no se suben sin su permiso.

## Cómo funciona

- **La compra la firma Apple.** La app la manda a `POST /api/me/plan` y Apple avisa de cada renovación, vencimiento o devolución en
  `POST /api/app-store` (misma función, por `vercel.json`). `api/_lib/appStore.js` comprueba la firma hasta la raíz de Apple: lo que diga la
  app sin esa firma no cuenta. Ninguna clave del App Store hace falta ni se guarda.
- **Dónde queda:** en `user_plans`, que ya existía (sin migración): `plan = plus`, `expires_at`, `granted_by = app_store` y en `notes` el número
  de la compra y cuándo la firmó Apple. Con eso una renovación encuentra su cuenta y un aviso atrasado no pisa uno nuevo.
- **Una compra es de una sola cuenta de Focus.** Desde otra cuenta en el mismo iPhone se pregunta, y si la persona dice que sí, se cambia.
- **Nunca se le quita a alguien lo que ya tenía** (`admin`, `pro` o un Plus regalado).
- **Las compras de prueba** (TestFlight y la revisión de Apple, `Sandbox`) no se cobran, vencen solas y valen igual.

## En App Store Connect (en borrador desde el 01-01-2027, sin enviar)

- La dirección de los avisos de Apple ya está puesta, en producción y en pruebas (versión 2): `https://www.usefocus.me/api/app-store`.
- Grupo «Focus Plus» (`22800522`), con las dos en el mismo nivel: pasar de una a otra es un cambio, no una mejora ni una rebaja.
- `me.usefocus.app.plus.monthly` (`6855310273`) y `me.usefocus.app.plus.yearly` (`6855311578`), en los mismos 17 países de la app, una licencia
  por persona y sin prueba gratis. Los precios viven ahí: la app los lee del App Store y no van escritos en el código.
- **La 1.0 sale sin Plus.** Apple no acepta funciones escondidas (regla 2.3.1), así que desde la build 148 lo que se publica no lleva la compra:
  la tienda de Apple se compila solo con `FOCUS_PLUS`, que está en la configuración de pruebas y no en la de publicar. Las 146 y 147 sí la
  traen, apagada, y no se envían.

## Para prenderla

1. En App Store Connect: el acuerdo de apps de pago firmado y con banco, el grupo «Focus Plus» con `me.usefocus.app.plus.monthly` y
   `me.usefocus.app.plus.yearly` (los nombres no se pueden cambiar ni volver a usar).
2. Agregar `FOCUS_PLUS` a la configuración Release de la app (`SWIFT_ACTIVE_COMPILATION_CONDITIONS` en `project.pbxproj`) y publicar esa build:
   quien tenga una anterior no puede comprar hasta actualizar. `tests/focus-plus.test.js` falla si la bandera y `SALE` no van juntas.
3. Sumar al final de la descripción de la ficha «Términos de uso: https://www.usefocus.me/terminos» (Apple lo pide a las apps con suscripción) y
   enviar los dos productos junto con la versión que los trae, con `inReview: true` en `SALE` mientras Apple la mira: así la cuenta de la
   revisión (`early_access`) los ve. Hasta entonces solo los ven las cuentas `admin`. En una versión que todavía no los envía, `inReview` queda
   en falso: que quien revisa encuentre una compra sin enviar es motivo de rechazo.
4. Aprobados, `SALE = { isOn: true, since: '<fecha y hora en UTC>' }`. Desde ahí cambian los límites del plan gratis, la app ofrece Plus y la guía
   lo cuenta. Revisar el mismo día `index.html` («empieza gratis» sigue siendo cierto), `public/terminos.html`, `public/privacidad.html` y las
   respuestas de privacidad de la ficha (historial de compras, unido a la cuenta).

## En la app (desde la build 146)

- **`PlusStore.isShown` decide si existe**: solo con `onSale` del servidor y los productos cargados del App Store, o si la persona ya lo tiene.
  Mientras no, no hay fila en Ajustes, ni botón, ni frase que lo abra. Nunca se ofrece en una notificación ni al abrir la app: solo en Ajustes y
  donde de verdad se acabaron los mensajes o los encargos.
- **`Services/PlusShop.swift`** es lo único que toca StoreKit. `State/PlusStore.swift` lleva la compra a la cuenta: **una compra no se da por
  terminada (`finish`) hasta que el servidor contestó**, así el iPhone la vuelve a entregar si se cortó. Lo que llega solo (renovaciones,
  aprobaciones) no le quita la suscripción a otra cuenta; comprar o «Usarla aquí», sí.
- **`Views/PlusView.swift`**: lo que se cobra es lo que más se ve, y antes de comprar se lee cuánto, cada cuánto y cómo se deja (regla 3.1.2 de
  Apple). «Restaurar», «Términos» y «Privacidad» van siempre. Al comprarlo, lo que esperaba cupo sigue solo (`FocusDataStore.planImproved`).
- **Se acabaron los mensajes de hoy** tiene su propia tarjeta (`NovaFeedbackView.limitCard`), para todos: no es una falla. Dice a qué hora
  vuelven y deja lo escrito como tarea. La reconoce por cómo empieza el texto (`NovaQuotaDetails.outOfMessages`), también al volver a abrir la app.

Pruebas: `tests/focus-plus.test.js`, con un App Store de mentira que firma de verdad (`tests/helpers/appleStore.js`); en la app, `PlusTests` y
`PlusUITests`. `--ui-testing --plus-preview=offer|plain|bought|ended|founder|gift|waiting|offline|elsewhere` muestra cada caso sin cobrar nada.
`PlusShopTests` compra de verdad en el App Store de pruebas de Xcode (`FocusTests/FocusPlus.storekit`); desde iOS 26.3 no carga fuera de Xcode por
una falla de Apple, y ahí se salta: corre en iOS 17 y 18, en GitHub.
