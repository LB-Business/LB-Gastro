# LB Gastro para iPhone

App global para propietarios — v0.6.2, build 5.
API: https://api-gastro.lbcodeworks.com.ar

Este proyecto contiene el código fuente Flutter, no un IPA firmado.
No incluye los datos de la tablet, contraseñas o tokens de dispositivos.
No requiere actualizar el backend si el servidor ya usa la versión compatible 0.6.2 o posterior.

## 1. Preparar en macOS

Extraé el ZIP en Descargas. Desde Terminal:

```bash
cd ~/Downloads/owner-app
flutter doctor -v
bash scripts/prepare-ios.sh
flutter analyze
flutter test
flutter build ios --debug --no-codesign
open ios/Runner.xcworkspace
```

El script crea la carpeta ios si todavía no existe, aplica el nombre, el ícono
y el permiso para Face ID y descarga las dependencias.

## 2. Firmar e instalar

En Xcode: Runner (proyecto) > Runner (TARGETS) > Signing & Capabilities.
Seleccioná tu Team y activá Automatically manage signing. Conservá un único
Bundle Identifier para futuras compilaciones de LB Gastro; si todavía no
registraste uno, podés usar com.lbcodeworks.lbgastro.

En Signing & Capabilities agregá Keychain Sharing para asegurar el
funcionamiento del almacenamiento seguro de la sesión biométrica.
No hace falta configurar App Groups compartidos.

Conectá el iPhone por USB, pasá el dispositivo a la máquina virtual, desbloquealo
y aceptá confiar en la Mac. Activá Modo de desarrollador si iOS lo solicita
(Ajustes > Privacidad y seguridad). Elegí tu iPhone como destino de Runner
y presioná Run (▶). Si iOS solicita confiar en el desarrollador, hacelo
en Ajustes > General > VPN y gestión de dispositivos.

También podés instalar en release desde Terminal, una vez firmada la app:
```bash
flutter devices
flutter run --release -d ID_DEL_IPHONE
```

Entrá con tu usuario de propietario y activá el acceso biométrico si lo
deseás. Verificá que el login, las consultas de ventas y Face ID funcionen.

Una cuenta Apple gratuita permite pruebas personales, pero la firma dura
siete días. Para entregar la app a los clientes, recomendamos TestFlight
y posteriormente App Store con una cuenta Apple Developer.

Si la Mac es virtual y no reconoce el iPhone, verificá el passthrough USB
y que la versión de Xcode sea compatible con la versión de iOS del teléfono.
No se ha compilado este proyecto en Xcode desde el entorno de entrega.
