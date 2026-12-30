# LB Gastro — iOS nativo

Migración de la aplicación del propietario (Flutter 0.10.1+14) a Swift y SwiftUI.
Versión propuesta: **0.11.0**. Compatible con iOS/iPadOS 15 o posterior.
No es la caja de Windows ni modifica el servidor, el panel web o las bases de datos.

## Proyecto

Abrir `LBGastro.xcodeproj` en Xcode. El scheme compartido es **LBGastro**.
No se necesita Flutter, Dart ni CocoaPods. Firebase Core y Firebase Messaging se
resuelven con Swift Package Manager. El archivo de configuración cliente de Firebase
es el mismo del proyecto original. No contiene la clave privada .p8 ni una cuenta de
servicio del backend. El identificador de aplicación se conserva: `com.lbcodeworks.lbgastro`.
La aplicación usa HTTPS y la misma API: `https://api-gastro.lbcodeworks.com.ar`.

## Compilar desde Windows (Codemagic)

1. Aplicar el parche de migración en la raíz del repositorio existente.
   El código Flutter y Android sigue intacto como respaldo. Este proyecto vive en
   `ios-native/`; abrir `ios-native/LBGastro.xcodeproj` para iOS nativo.
2. Revisar git status y subir los cambios al repositorio privado de siempre.
3. En Codemagic elegir el workflow `ios-testflight-swift` del codemagic.yaml
   **de la raíz del repositorio**. El workflow anterior `ios-testflight` queda
   disponible solo como respaldo y compila Flutter.
4. Mantener la integración App Store Connect **LB-CodeWorks**, los certificados y
   perfiles de distribución del mismo Team de Apple y el App ID existente.
5. El nuevo workflow calcula el build con PROJECT_BUILD_NUMBER + BUILD_NUMBER_OFFSET
   (15 por defecto). Si ya existe un build 0.11.0 con número superior, aumentar
   BUILD_NUMBER_OFFSET en el codemagic.yaml de la raíz.
6. Codemagic ejecuta los tests en simulador, firma y genera el IPA, que sube a
   App Store Connect sin enviar automáticamente a revisión ni publicar.
   Probar el build procesado en TestFlight.

La versión de marketing 0.11.0 debe ser superior a la versión actualmente publicada.
Si no lo es, cambiar MARKETING_VERSION en el proyecto o en scripts/create-project.py
y regenerar el .xcodeproj (y ajustar los números correspondientes).

## Mac / Xcode

Abrir el proyecto, esperar la resolución de Swift Packages, seleccionar el Team de Apple
y un simulador o iPhone. Ejecutar Product → Test antes de Archive.
Para generar el proyecto de nuevo, desde la raíz:

    python3 scripts/create-project.py

Para validar su estructura sin Xcode:

    python3 scripts/validate-project.py

Para compilar fuera de Xcode es necesario un entorno con SDK iOS, Firebase SwiftPM,
firmas y perfiles compatibles. El flujo de WSL/xtool que se usó para otras
aplicaciones no fue comprobado para esta dependencia binaria de Firebase; por eso
el flujo entregado es el de Codemagic ya utilizado por LB Gastro.

## Funciones trasladadas

- Sesión de propietario, cambio obligatorio de contraseña temporal, cierre de sesión.
- Face ID/Touch ID: sesión revocable (no contraseña), Keychain con biometría actual,
  validación de la sesión contra el servidor. Si Face ID se cancela, volver a ingresar
  con contraseña. Al migrar, iniciar sesión una vez con la contraseña; la sesión
  Flutter previa no se importa al Keychain nativo. Para revocar esa sesión anterior,
  podés cerrar sesión en Flutter antes de instalar la versión Swift.
- Panel general, proyección mensual del servidor, comparaciones, medios de pago,
  productos más vendidos y gráfico de ventas con detalle al tocar las barras.
- Consulta por día, semana (lunes a domingo) o mes; seleccionar fechas anteriores.
- Turnos diarios y resumen de ventas por horarios, efectivo esperado/contado,
  caja cuadrada, faltantes y sobrantes, unidades conciliadas por categoría.
  No se presenta un total parcial si una fecha falla o el servidor trunca el listado.
  Para no saturar el VPS, el resumen mensual consulta fechas en serie.
- Pedidos con los filtros existentes y paginación de 50, ticket interno de solo lectura.
- Avisos dentro de la app, leídos/no leídos, paginación y registro de FCM con el backend.
- Stock por caja, diferenciando Sin cargar, Agotado y Stock bajo.
- Exportar el Excel existente del servidor y compartirlo con la hoja nativa de iOS.
- Actualización al volver al primer plano y cada 15 segundos; se suspende el polling
  en segundo plano. Los datos se conservan temporalmente en memoria ante un error,
  no se guardan como histórico offline. El propietario sigue necesitando Internet
  para recibir nuevos datos; la caja de Windows sigue trabajando independientemente.

## Pruebas de aceptación previas a distribuir

- [ ] Compilar en Xcode/Codemagic, resolver Firebase y ejecutar DomainTests.
- [ ] Instalar por TestFlight como actualización de la app de propietario.
- [ ] Ingresar con la cuenta vigente, verificar el negocio correcto y los mismos datos.
- [ ] Probar contraseña temporal, cambio de contraseña, logout y expiración.
- [ ] Activar Face ID, cerrar la app, abrir e ingresar; cancelar Face ID y usar clave.
- [ ] Verificar ventas diarias/semanales/mensuales contra la app Flutter (mismos periodos).
- [ ] Verificar arqueo esperado/contado, faltantes, sobrantes y unidades de un turno.
- [ ] Filtrar pedidos por número, fechas, medio de pago, anulados; cargar otra página.
- [ ] Abrir ticket interno, comprobar cantidades, notas y montos.
- [ ] Ver stock cero, sin cargar y stock bajo; desconectar Internet y revisar la advertencia.
- [ ] Activar avisos en iPhone; probar pantalla activa, segundo plano y app cerrada.
- [ ] Marcar un aviso y todos; comprobar badge. Validar que el backend registre FCM.
- [ ] Exportar Excel, abrirlo y comprobar el contenido.
- [ ] Verificar que todas las ventas, usuarios, dispositivos y configuraciones del VPS siguen intactos.
- [ ] Revisar los datos declarados en privacidad de App Store Connect y export compliance.
      El manifiesto incluido documenta el uso de UserDefaults; Firebase aporta los
      manifiestos de sus paquetes.

## Estado de entrega

Se verificó la estructura estática del proyecto, los archivos de configuración,
los assets, el identificador de Firebase y los endpoints respecto del ZIP original.
El usuario compiló correctamente con xtool la variante de prueba sin Firebase push.
La variante de distribución con Firebase, XCTest y firma de Apple todavía se deben validar en Codemagic. No se ha instalado ni probado en un iPhone, ni se ha
validado el comportamiento real de autenticación, FCM, firma o publicación.
No se desplegó ningún cambio a la VPS ni se modificó el código Flutter original.
