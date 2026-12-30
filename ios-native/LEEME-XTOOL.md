# LB Gastro 0.11.0 – xtool 1.27 (WSL)

Este proyecto incluye dos formas de compilación, con el mismo código SwiftUI:
- `Package.swift` + `xtool.yml`: prueba local en iPhone desde WSL. No depende de Firebase, ni solicita notificaciones push. La bandeja de avisos de la API sigue funcionando con la aplicación en primer plano. No es un build para distribuir.
- `LBGastro.xcodeproj` + `codemagic.yaml`: proyecto normal de iOS, con Firebase Messaging y APNs. Sigue siendo el camino de publicación en App Store Connect.

El identificador base es `com.lbcodeworks.lbgastro` en ambos. xtool firma con su método de desarrollo y puede agregar un prefijo al bundle ID; por eso puede aparecer una app adicional aunque el ID de origen sea el mismo. No se necesita desinstalar Flutter para iniciar la prueba. Si efectivamente se reemplaza la app de producción, no habrá avisos push hasta volver a instalar una versión completa. Se conserva la API, VPS, usuarios, ventas y stock. La sesión nativa requiere iniciar sesión de nuevo.

## Compilación

Abrir Ubuntu (no PowerShell), desde esta carpeta:

    xtool devices
    xtool dev build

Si la compilación termina sin errores y hay un iPhone conectado por USB:

    xtool dev

Si xtool solicita autorización, utilizar tu propia cuenta Apple Developer. No copiar credenciales ni claves privadas al proyecto. Si iOS solicita Modo de desarrollador, habilitarlo desde Ajustes → Privacidad y seguridad → Modo de desarrollador, reiniciar y confirmar.

El código usa Swift 5 como modo de lenguaje dentro de la herramienta Swift 6.4; las vistas, autenticación y API son las mismas del proyecto Swift original. La configuración de recursos utiliza el icono PNG y un recurso SwiftPM para el logo, evitando compilar el catálogo Xcode en WSL. El flag GASTRO_XTOOL_TEST solo se define en el manifest SwiftPM, no en el Xcode project.

Se ha revisado la estructura del proyecto, sus referencias y la configuración, pero no se dispone de xtool ni del SDK iOS en el entorno donde se preparó este ZIP. La compilación, firma e instalación tienen que verificarse en tu PC. Si hay errores, conservar y enviar el texto.

## Corrección 1 – compilación
Se separaron las 47 propiedades envueltas en @State / @Published que estaban declaradas
en grupos de 12 líneas. El compilador de iOS 27.3 en xtool 1.27 rechazaba dichos grupos.
La corrección aplica también al proyecto Xcode dentro de este ZIP. No modifica el
comportamiento, la API ni la configuración de producción. Falta recompilar en WSL.
