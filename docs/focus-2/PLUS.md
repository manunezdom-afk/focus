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

## Para prenderla

1. En App Store Connect: el acuerdo de apps de pago firmado y con banco, el grupo «Focus Plus» con `me.usefocus.app.plus.monthly` y
   `me.usefocus.app.plus.yearly` (los nombres no se pueden cambiar ni volver a usar) y la dirección de avisos de la versión 2:
   `https://www.usefocus.me/api/app-store`, en producción y en pruebas.
2. Enviar los dos productos junto con la versión que los trae, con `inReview: true` en `SALE` mientras Apple la mira: así la cuenta de la
   revisión (`early_access`) los ve. Hasta entonces solo los ven las cuentas `admin`. En una versión que todavía no los envía, `inReview` queda
   en falso: que quien revisa encuentre una compra sin enviar es motivo de rechazo.
3. Aprobados, `SALE = { isOn: true, since: '<fecha y hora en UTC>' }`. Desde ahí cambian los límites del plan gratis, la app ofrece Plus y la guía
   lo cuenta. Revisar el mismo día `index.html` («empieza gratis» sigue siendo cierto), `public/terminos.html`, `public/privacidad.html` y las
   respuestas de privacidad de la ficha (historial de compras, unido a la cuenta).

Pruebas: `tests/focus-plus.test.js`, con un App Store de mentira que firma de verdad (`tests/helpers/appleStore.js`).
