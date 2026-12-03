# 📱 FinFlow AI — Suite Financiera Inteligente Multimoneda para iOS

> **Tu control financiero multimoneda con IA en un solo toque: escanea boletas, evita duplicados y proyecta tu flujo de caja en tiempo real.**

> [!IMPORTANT]
> ### 🤖 INSTRUCCIÓN OBLIGATORIA PARA CUALQUIER AGENTE / IA
> Este archivo contiene la **visión, arquitectura y estado completo de FinFlow AI**. 
> 1. **Lee este archivo** antes de modificar cualquier línea de código.
> 2. **Regla de oro para agentes:** Cada vez que agregues una función, corrijas un bug o modifiques una vista, **debes actualizar obligatoriamente la sección `10. Historial de Cambios (Changelog)` al final de este documento**, detallando qué cambiaste y en qué archivo.

---

## 1. 💡 ¿Qué es FinFlow AI y qué problema resuelve?
**FinFlow AI** es una aplicación nativa para iOS (iPhone) desarrollada en **SwiftUI** bajo arquitectura **MVVM**, dirigida a **freelancers con ingresos variables por proyecto**, **trabajadores independientes con sueldo fijo (en moneda local o extranjera)** y **pequeñas empresas** que manejan ingresos y gastos en **múltiples monedas** (Soles, Dólares, Euros, etc.).

### Problema que resuelve:
* Registrar operaciones en divisas extranjeras o múltiples pagos diarios manualmente causa desorden contable, duplicaciones y pérdida de control sobre cuánto dinero queda realmente libre al mes.
* La volatilidad del tipo de cambio afecta el flujo de caja sin que el usuario pueda anticiparlo.

### Solución de FinFlow AI:
1. **Moneda Base Contable:** El usuario define una moneda principal (por defecto `🇵🇪 PEN` Soles). Toda la contabilidad y balances se consolidan en esa moneda con conversión visual instantánea.
2. **Registro Cero-Fricción en Segundos:**
   * **Express 1-Toque & Modo Ráfaga:** Atajos frecuentes personalizables, chips de monto rápido y registro continuo para ventas o gastos seguidos sin salir de la pantalla.
   * **Auto-Detección de Capturas y Boletas (2 min):** Al volver a la app tras tomar captura de Yape, BCP o Interbank (o fotografiar una boleta), Apple Vision la analiza automáticamente y abre una confirmación en 1 toque.
   * **Share Extension & Centro de Control (iOS 18+):** Comparte imágenes o PDFs directo desde tu app bancaria o Archivos hacia FinFlow AI, o lanza el escáner/registro desde el Centro de Control, Widgets y Siri Shortcuts.
3. **Escáner Inteligente On-Device (Apple Vision + PDFKit) y Anti-Duplicados:** Lee boletas, PDFs y constancias bancarias localmente (sin enviar fotos a servidores externos), extrayendo comercio, divisa, monto, fecha/hora exacta y Nro. de operación con bloqueo multi-criterio de duplicados.
4. **Inteligencia, Proyecciones y Nube Segura:** Alerta sobre gastos anómalos ($\mu + 1.75\sigma$), proyecta flujo de caja a 30/60/90 días, simula riesgo cambiario ($\pm 15\%$) y sincroniza cuentas individuales y de empresa (con roles) en **Supabase** usando **JWT en iOS Keychain**, **2FA por correo OTP** y **Row Level Security (RLS)**.

---

## 2. 🛠️ Especificaciones Técnicas y Entorno
* **Plataforma:** iOS 16.0+ (Optimizada para iPhone 15 Pro y superiores; soporta `ControlWidget` en iOS 18+).
* **Xcode:** Xcode 26.6 (compatible con Xcode 16+).
* **Lenguaje:** Swift 5.0.
* **Arquitectura:** MVVM (`Models/`, `Services/`, `ViewModels/FinanceStore.swift`, `Views/`, `Components/`).
* **Frameworks:** SwiftUI, Swift Charts, Apple Vision (`VNRecognizeTextRequest`), PDFKit, PhotosUI, WidgetKit, AppIntents, Security (Keychain) y `URLSession`.
* **Backend en la Nube:** Supabase Auth + PostgreSQL + RLS (sin dependencias externas SPM).
* **Ruta del Proyecto en la Mac:** `/Users/mathi/.gemini/antigravity/scratch/FinFlowAI/`
* **Archivo de Proyecto Xcode:** `/Users/mathi/.gemini/antigravity/scratch/FinFlowAI/FinFlowAI.xcodeproj`

---

## 3. 📂 Estructura del Código Fuente

```text
FinFlowAI/
├── FinFlowAIApp.swift               # Punto de entrada de la aplicación iOS (@main)
├── ContentView.swift                # Enrutamiento Auth / Onboarding / TabView, Deep Links y Auto-Detección
├── Info.plist                       # Esquema URL personalizado (finflowai://)
├── PrivacyInfo.xcprivacy            # Privacy Manifest oficial para App Store (UserDefaults & FileTimestamp)
├── Assets.xcassets/                 # Catálogo de recursos e ícono oficial AppIcon (1024x1024)
├── FinFlowAI.entitlements           # App Group compartido (group.com.finflow.FinFlowAI)
├── Secrets.example.plist            # Plantilla de variables Supabase (Secrets.plist está en .gitignore)
├── supabase_schema.sql              # Esquema PostgreSQL idempotente, RLS, RPCs y eliminación total de cuenta
│
├── Models/                          # Modelos de Datos (Codable)
│   ├── AccountProfile.swift         # Perfil Individual/Empresa, Enfoque (Freelancer/Sueldo Fijo), Presets y Auto-Captura
│   ├── Currency.swift               # Divisas (PEN, USD, EUR, etc.), RateType (Compra/Venta) y ExchangeSource
│   ├── Category.swift               # Categorías personales y de negocio con iconos y colores
│   ├── Transaction.swift            # Modelo TransactionItem con fecha exacta y huellas anti-duplicados
│   ├── Budget.swift                 # Modelo CategoryBudget para límites mensuales
│   └── PendingInvoice.swift         # Modelo PendingInvoice para cuentas por cobrar/pagar
│
├── Services/                        # Capa de Lógica, Red, OCR y Persistencia
│   ├── PersistenceService.swift     # Guardado permanente y borrado en disco (Documents/finflow_database_<uid>.json)
│   ├── KeychainService.swift          # Almacenamiento cifrado de JWT, Refresh Token y estado 2FA en iOS Keychain
│   ├── SupabaseConfig.swift           # Carga segura de SUPABASE_URL y SUPABASE_ANON_KEY desde Secrets.plist / env
│   ├── SupabaseService.swift          # Cliente REST Supabase (Auth, 2FA Email OTP, RLS, Empresa, Presupuestos y Cuentas)
│   ├── AppGroupBridge.swift         # Puente App Group para Widget, Centro de Control y Share Extension
│   ├── CurrencyConverterService.swift # Motor de cambio: SUNAT vs Mercado, Compra/Venta y API en vivo
│   ├── ReceiptScannerService.swift  # Motor OCR (Apple Vision + PDFKit) con detección de fecha exacta y Nro. Op
│   ├── ScreenshotAutoDetectorService.swift # Auto-detección de capturas recientes en ventana de N minutos
│   └── PDFReportGenerator.swift     # Generador de reportes en PDF formal vía UIGraphicsPDFRenderer
│
├── ViewModels/                      # Capa de Estado (MVVM puro)
│   ├── AuthViewModel.swift          # Estado y validación de inicio de sesión, registro y 2FA por correo
│   └── FinanceStore.swift           # ObservableObject central y fachada hacia servicios, anti-duplicados y sync nube
│
├── Views/                           # Vistas de la Aplicación (sin llamadas directas a servicios)
│   ├── AuthView.swift               # Login, registro (mínimo 8 caracteres) y verificación 2FA Email OTP
│   ├── OnboardingView.swift         # Asistente de cuenta (Persona Individual vs Empresa, Freelancer vs Sueldo Fijo)
│   ├── DashboardView.swift          # Balance consolidado, accesos Express/PDF/Captura y tarjeta de perfil
│   ├── QuickExpressRegisterView.swift # Registro en 1 toque, atajos frecuentes y Modo Ráfaga
│   ├── QuickConfirmTransactionSheet.swift # Confirmación rápida con contador y aviso anti-duplicados
│   ├── AddTransactionView.swift     # Formulario completo con cámara, importador PDF y fecha/hora exacta
│   ├── TransactionListView.swift    # Historial completo con buscador por moneda, cliente o Nro. Operación
│   ├── BudgetsAndPendingView.swift  # Presupuestos con barras de progreso + Cuentas por Pagar/Cobrar en la nube
│   ├── AnalyticsView.swift          # Diagnóstico por perfil, proyección 30/60/90 días y simulador cambiario
│   ├── CompanyTeamView.swift        # Gestión de equipo de empresa, invitaciones, código y roles
│   └── SettingsView.swift           # Perfil individual/empresa, Auto-Captura 2 min, 2FA, tasas y borrado de cuenta
│
├── SharedIntents/                   # App Intents compartidos entre App y Widget/Control Center
│   └── ControlIntents.swift         # OpenExpressRegisterIntent y OpenReceiptScannerIntent
│
├── Intents/                         # Atajos Siri / Botón de Acción
│   └── FinFlowShortcuts.swift       # AppShortcutsProvider de FinFlow AI
│
├── ControlsExtension/               # Widget Extension (Widgets + Centro de Control iOS 18+)
│   ├── FinFlowControlsBundle.swift  # Widget de acceso rápido y ControlWidget para Centro de Control
│   ├── Info.plist
│   └── FinFlowControlsExtension.entitlements
│
├── ShareExtension/                  # Extensión Compartir iOS (Imágenes y PDFs desde bancos/Archivos)
│   ├── ShareViewController.swift    # Análisis OCR/PDF instantáneo, avisos de error y confirmación en 1 toque
│   ├── Info.plist
│   └── FinFlowShareExtension.entitlements
│
└── Components/                      # Componentes UI Reutilizables
    ├── CurrencyBadge.swift          # Insignia horizontal protegida contra deformación (ej. 🇺🇸 USD • TC 3.75)
    ├── StatCard.swift               # Tarjeta con gradiente para ingresos y gastos totales
    ├── TransactionRowView.swift     # Fila de historial con fecha/hora exacta, Nro. Op y conversión
    ├── CameraWithGalleryView.swift  # Cámara con miniatura directa a la galería de fotos (PhotosPicker)
    └── ImagePickerView.swift        # Puente SwiftUI a UIImagePickerController (Cámara y Galería)
```

---

## 4. 💱 Motor de Divisas y Cotizaciones
* **Distinción Compra / Venta:** 
  * Los **Gastos** en moneda extranjera cotizan automáticamente con tasa de **Venta**.
  * Los **Ingresos/Cobros** en moneda extranjera cotizan con tasa de **Compra**.
* **Fuentes disponibles:**
  * `SUNAT Oficial`: Tasa contable tributaria.
  * `Mercado / Paralelo`: Casas de cambio online / calle (Kambista, Rextie).
  * `Manual (Personalizado)`: Para ingresar el tipo de cambio exacto que cobró el banco.
* **Conectividad:** Consulta la API pública `https://open.er-api.com/v6/latest/USD` en segundo plano con respaldo offline inmediato.

---

## 5. 📷 Escáner OCR de Boletas (Apple Vision)
* Ubicado en: [`ReceiptScannerService.swift`](file:///Users/mathi/.gemini/antigravity/scratch/FinFlowAI/FinFlowAI/Services/ReceiptScannerService.swift)
* Extrae automáticamente:
  1. **Comercio/Proveedor:** Línea superior de cabecera.
  2. **Moneda:** Detecta `USD`, `US$`, `S/`, `PEN`, `EUR`, `€`.
  3. **Monto Total:** Busca patrones en líneas que digan `TOTAL`, `IMPORTE`, `NETO`, o selecciona la cifra mayor del comprobante.
* **100% Local:** Corre en el chip del iPhone sin enviar fotos a servidores externos.

---

## 6. 🧠 Funciones Inteligentes (FinFlow AI)
1. **Detección Matemática de Anomalías:** En [`FinanceStore.swift`](file:///Users/mathi/.gemini/antigravity/scratch/FinFlowAI/FinFlowAI/ViewModels/FinanceStore.swift), calcula la Media ($\mu$) y Desviación Estándar ($\sigma$) de los gastos de la categoría. Si el nuevo gasto supera $\mu + 1.75\sigma$, se etiqueta como gasto atípico y lanza una advertencia.
2. **Proyección Predictiva de Flujo de Caja:** En [`AnalyticsView.swift`](file:///Users/mathi/.gemini/antigravity/scratch/FinFlowAI/FinFlowAI/Views/AnalyticsView.swift), calcula el saldo estimado a **30, 60 y 90 días** integrando el ritmo diario histórico con las cuentas por cobrar y por pagar pendientes de vencimiento.
3. **Simulador de Riesgo Cambiario:** Slider dinámico de $\pm 15\%$ para prever el sobrecosto o ahorro en gastos en dólares.

---

## 7. 🎯 Presupuestos y Cuentas Pendientes
* **Presupuestos:** Permite fijar límites mensuales en moneda base. Barras de progreso con código de color: 🟢 Verde (<70%), 🟠 Naranja (70-90%), 🔴 Rojo (>90% o excedido).
* **Cuentas por Pagar (Proveedores) / Cobrar (Clientes):** Control de vencimientos, indicador de días restantes y botón de marcar como cancelado.

---

## 8. 💾 Persistencia de Datos
* Administrada por [`PersistenceService.swift`](file:///Users/mathi/.gemini/antigravity/scratch/FinFlowAI/FinFlowAI/Services/PersistenceService.swift).
* Archivo local: `Documents/finflow_database.json`.
* **Garantía:** Los datos nunca se borran al cerrar la app o reiniciar el iPhone.

---

## 9. ⚙️ Guía de Instalación, Prueba de IA y Entregables

### Pasos para compilar y ejecutar desde cero:
1. **Configurar secretos de Supabase (fuera de Git):**
   - Duplica `FinFlowAI/Secrets.example.plist` como `FinFlowAI/Secrets.plist` (este archivo está excluido en `.gitignore`).
   - Ingresa tu `SUPABASE_URL` y `SUPABASE_ANON_KEY` (Publishable key).
   - Ejecuta [`supabase_schema.sql`](file:///Users/mathi/.gemini/antigravity/scratch/FinFlowAI/FinFlowAI/supabase_schema.sql) en el **SQL Editor** de tu proyecto Supabase para crear `companies`, `company_members`, `profiles`, `transactions`, `budgets`, `pending_invoices`, sus políticas RLS y las RPCs seguras.
2. **Regenerar proyecto Xcode (si agregas archivos o `Secrets.plist`):**
```bash
python3 /Users/mathi/.gemini/antigravity/scratch/generate_xcodeproj.py
```
3. **Compilar y ejecutar en Xcode (`Xcode 26.6`, iOS `16.0+`):**
```bash
xcodebuild -project /Users/mathi/.gemini/antigravity/scratch/FinFlowAI/FinFlowAI.xcodeproj \
  -scheme FinFlowAI -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath /Users/mathi/.gemini/antigravity/scratch/DerivedData build
```

### Cómo probar la función de IA en el flujo principal:
1. Inicia sesión con la cuenta de prueba **`demo@finflow.ai`** / **`DemoFinFlow2026!`** (o crea una cuenta nueva desde cero).
2. En el **Dashboard**, toca **`+`** → **Escanear Boleta o Galería** (o **PDF / Foto**), selecciona una boleta física o constancia bancaria (ej. Yape/BCP/Mass).
3. Observa el indicador de análisis de **Apple Vision (`VNRecognizeTextRequest`)**, verifica el monto, divisa, fecha/hora exacta y código de operación extraídos automáticamente (con alerta anti-duplicados y detección estadística de anomalías $\mu + 1.75\sigma$) y confirma el registro.

### Capturas y Enlaces de Presentación:

| Dashboard Multimoneda & Swift Charts | Registro Express 1-Toque & Modo Ráfaga | Confirmación Rápida con Apple Vision OCR |
| :---: | :---: | :---: |
| <img src="docs/screenshots/dashboard.png" width="240" alt="Dashboard Multimoneda"/> | <img src="docs/screenshots/express_register.png" width="240" alt="Registro Express 1-Toque"/> | <img src="docs/screenshots/ocr_confirm.png" width="240" alt="Confirmación Rápida OCR"/> |
| Balance consolidado, accesos Express/PDF/Captura y Radar Freelancer. | Atajos frecuentes, chips de monto y Modo Ráfaga continuo. | Extracción automática de monto, divisa, fecha exacta y `Nro. Op`. |

| Escáner Cámara, Galería & PDF | Historial Multimoneda | Analytics & Proyección IA | Presupuestos Mensuales |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/add_scanner.png" width="200" alt="Escáner OCR y PDF"/> | <img src="docs/screenshots/history.png" width="200" alt="Historial Multimoneda"/> | <img src="docs/screenshots/analytics.png" width="200" alt="Analytics y Proyección"/> | <img src="docs/screenshots/budgets.png" width="200" alt="Presupuestos y Cuentas"/> |
| Cámara con galería directa, PDFKit y tasa Compra/Venta. | Filtros, buscador y badges de tasa + código de operación. | Proyección 30/60/90 días y simulador cambiario ±15%. | Límites mensuales sincronizados en la nube. |

* **Video Demo en YouTube (3 a 5 min narrado):** [Ver Demo en YouTube](https://youtube.com/shorts/ClfeH5Sdmuc?si=E0701SOsAoqjC0b0)
* **Ficha en Vitrina Tecsup:** `[Enlace pendiente: Ficha en Vitrina Tecsup]`
* **Diapositivas (Google Slides):** `[Enlace pendiente: Presentación en Google Slides]`

### 👥 Equipo de Desarrollo:
* **Cardenas Concha Mathias**
* **Figueroa Cordova Marco**
* **Flores Cama Adria**
* **Tapara Haiku Ruberth**
* **Huittocccollo Sucapuca Jeferson**

---

## 10. 📜 Historial de Cambios (Changelog)

### [v2.7.1] — Pulido Visual de Tarjetas/Historial y Capturas Oficiales en README
* **Ajuste tipográfico y responsive (`StatCard.swift`, `TransactionRowView.swift`, `BudgetsAndPendingView.swift`, `AnalyticsView.swift`):** Evitado el salto de línea en montos grandes dentro de `StatCard` y filas de `TransactionRowView` (`.lineLimit(1)` + `.minimumScaleFactor` + `.layoutPriority(1)` + scroll horizontal en badges), corregido el título truncado en `BudgetsAndPendingView` (`"Presupuestos"`) y mejorado el cálculo de estabilidad Freelancer cuando aún no hay gastos en el mes actual.
* **Datos demo consistentes en mes vigente y soporte de captura (`FinanceStore.swift`, `SupabaseService.swift`, `ContentView.swift`):** Asegurado que `seedSampleData` genere movimientos dentro del mes calendario actual para reflejar barras reales en Presupuestos y Analytics, añadido modo `#if DEBUG` `UI_TEST_DEMO_MODE` / `SHOW_OCR_CONFIRM_DEMO` (excluyendo `demo_` de sincronización remota) y agregadas 7 capturas reales de la app en `docs/screenshots/` integradas en `README.md`.

### [v2.7.0] — MVVM Estricto, Sync Completo de Presupuestos/Cuentas, Eliminación Total y Preparación App Store
* **Arquitectura MVVM pura (`AuthViewModel.swift`, `FinanceStore.swift`, `AuthView.swift`, `ContentView.swift`, `DashboardView.swift`, `SettingsView.swift`, `AddTransactionView.swift`, `QuickConfirmTransactionSheet.swift`, `QuickExpressRegisterView.swift`, `BudgetsAndPendingView.swift`, `OnboardingView.swift`, `CompanyTeamView.swift`):** Creado `AuthViewModel` y ampliado `FinanceStore` como fachada única de estado y acciones hacia los servicios, eliminando observaciones y llamadas directas a singletons (`*.shared`) desde todas las vistas.
* **Sincronización en la nube de Presupuestos y Cuentas Pendientes (`supabase_schema.sql`, `SupabaseService.swift`, `FinanceStore.swift`, `BudgetsAndPendingView.swift`):** Añadidas tablas `budgets` y `pending_invoices` con políticas RLS (individual y empresa por roles), operaciones `fetch`/`upsert`/`delete` en Supabase, borrado por deslizamiento y recarga con `.refreshable`.
* **Eliminación completa de cuenta y datos (`supabase_schema.sql`, `SupabaseService.swift`, `PersistenceService.swift`):** Añadida RPC `delete_own_account()` (`SECURITY DEFINER`) que elimina `transactions`, `budgets`, `pending_invoices`, `company_members`, `companies` propios, `profiles` y el usuario en `auth.users` (con respaldo REST), además de limpiar credenciales en Keychain y eliminar el archivo JSON local (`deleteLocalData`).
* **Corrección de errores en OCR, Share Extension, Auth y UI (`ReceiptScannerService.swift`, `ShareViewController.swift`, `AuthViewModel.swift`, `AuthView.swift`, `CompanyTeamView.swift`, `DashboardView.swift`, `AddTransactionView.swift`):** Propagado `errorMessage` en fallos de `VNImageRequestHandler` y PDFs inválidos; aviso visual en `ShareExtension` cuando falla el OCR; validación de contraseña alineada a mínimo 8 caracteres en registro; alertas de error visibles en `CompanyTeamView` (`changeRole`, `removeMember`) y manejo explícito de `.failure` en `.fileImporter`.
* **Recursos App Store y compilación portátil (`Assets.xcassets`, `PrivacyInfo.xcprivacy`, `generate_xcodeproj.py`, `SettingsView.swift`):** Añadido catálogo `Assets.xcassets` con `AppIcon` (1024×1024), `PrivacyInfo.xcprivacy` (declaración de `UserDefaults` y `FileTimestamp`), actualizada `MARKETING_VERSION` a `2.7.0` (`CURRENT_PROJECT_VERSION = 3`) y reemplazada la referencia rígida a `Secrets.plist` por una fase de script condicional (`Copy Optional Secrets.plist`) para compilar limpiamente tras clonar desde GitHub.

### [v2.6.1] — 2FA por Correo, Pulido de Ajustes y Confirmación de Tasas en Vivo
* **2FA por Correo (Email OTP) (`SupabaseService.swift`, `AuthView.swift`, `SettingsView.swift`):** Reemplazado el flujo TOTP manual por **Verificación en 2 Pasos por Correo** usando Supabase `/auth/v1/otp` y `/auth/v1/verify` + `user_metadata.email_2fa_enabled`. Incluye reenvío de código y cancelación limpia.
* **Ajustes limpios y ordenados (`SettingsView.swift`, `CompanyTeamView.swift`):** Movidos **Cerrar Sesión** y **Eliminar mis datos** al final de Ajustes con alerta de confirmación irreversible, ocultadas secciones técnicas internas (*Almacenamiento Local*, *Sincronización*) y la opción temporal *Cambiar Tipo de Cuenta*. Eliminado el interruptor *Solo Capturas de Pantalla* (`ScreenshotAutoDetectorService.swift`, `AccountProfile.swift`) para detectar tanto capturas como fotos de boletas mientras Apple Vision filtra imágenes no financieras.
* **Feedback de Tasas en Vivo e Invitaciones (`CurrencyConverterService.swift`, `FinanceStore.swift`, `CompanyTeamView.swift`, `supabase_schema.sql`, `SupabaseService.swift`):** Añadida confirmación visual con fecha y hora (`Actualizado: dd/MM/yyyy HH:mm:ss`) al consultar `open.er-api.com`, `ShareLink` para compartir el código de empresa, upsert inmediato del perfil al reclamar una invitación, y nueva RPC `invite_company_member` que valida que el correo invitado no tenga una cuenta previa ni pertenezca a otra empresa mostrando alerta en pantalla.

### [v2.6.0] — Lógica Multiusuario de Empresa en la Nube (Roles y Sincronización Compartida)
* **Base de datos y RLS de Empresa (`supabase_schema.sql`, `SupabaseService.swift`):** Añadidas tablas `companies` y `company_members`, columnas `company_id` y `created_by_email` en `transactions`, funciones RPC seguras `join_company_by_code` y `claim_pending_company_invitations`, y políticas RLS por rol (`Jefe / Administrador`, `Subjefe / Supervisor`, `Trabajador`).
* **Gestión de Equipo e Invitaciones (`CompanyTeamView.swift`, `AccountProfile.swift`, `OnboardingView.swift`, `SettingsView.swift`):** Al crear una empresa el fundador obtiene rol Jefe y un código de invitación (`FF-...`), pudiendo invitar colaboradores por correo o compartir el código, cambiar roles o remover miembros. Quienes tienen invitación o código se unen desde el Onboarding.
* **Permisos por Rol y Sincronización en Vivo (`FinanceStore.swift`, `ContentView.swift`, `DashboardView.swift`, `TransactionListView.swift`, `TransactionRowView.swift`):** Los Trabajadores tienen acceso operativo limitado (registro de boletas/movimientos y vista de actividad sin Analytics/Presupuestos globales ni borrado), mientras Jefe y Subjefe acceden a la gestión completa. Añadida sincronización automática cada 12s en modo Empresa y atribución del autor (`Por: correo`).

### [v2.5.0] — Preparación Integral para Rúbrica, Seguridad de Secretos y Estados UI Completos
* **Seguridad de credenciales y Git (`.gitignore`, `Secrets.example.plist`, `Secrets.plist`, `SupabaseConfig.swift`, `generate_xcodeproj.py`):** Extraídas `SUPABASE_URL` y `SUPABASE_ANON_KEY` fuera del código fuente hacia `Secrets.plist` (ignorado en `.gitignore`), con plantilla `Secrets.example.plist` para el repositorio y carga automática en `Bundle.main`.
* **Estados de espera, vacío, error y éxito (`ReceiptScannerService.swift`, `ScreenshotAutoDetectorService.swift`, `CurrencyConverterService.swift`, `SupabaseService.swift`, `DashboardView.swift`, `AddTransactionView.swift`, `BudgetsAndPendingView.swift`, `AnalyticsView.swift`, `SettingsView.swift`):** Añadidos mensajes explícitos de análisis/espera y errores en OCR Apple Vision, alertas y botón de reintento ante fallos de red/sincronización con Supabase, estados vacíos con guías y CTA en Presupuestos y Analytics, y opción de eliminar datos de la cuenta.
* **MVVM puro (`FinanceStore.swift`, `DashboardView.swift`):** Movida la agregación de gastos por categoría (`CategorySpendItem` / `topExpenseCategories`) de la vista al `FinanceStore`.
* **Documentación completa (`README.md`):** Añadidos frase de impacto, versión de Xcode, pasos de configuración desde cero, guía de prueba de IA y sección de capturas/enlaces para YouTube y Vitrina.

### [v2.4.2] — Fix de Capturas Repetidas al Deslizar y Rol Jefe Automático en Empresa
* **Prevención de re-detección tras deslizar o cerrar (`QuickConfirmTransactionSheet.swift`, `ScreenshotAutoDetectorService.swift`):** Al cerrar o deslizar hacia abajo sin guardar, `onDisappear` marca el `assetID` como procesado y registra la huella descartada (`dismissedFingerprints`) para evitar que vuelva a saltar la misma captura al regresar a la app.
* **Onboarding Empresa con rol Jefe por defecto (`OnboardingView.swift`):** Al crear una cuenta nueva de empresa, el usuario creador recibe automáticamente el rol **Jefe / Administrador** sin tener que elegir entre subjefe/trabajador.
* **Normalización OCR Mass (`ReceiptScannerService.swift`):** Reconoce variantes OCR como `COMPANIA HARO DISCOUNT` / `DISCOUNT S.A.C.` como `Tiendas Mass`.

### [v2.4.1] — Fix de Insignia `Op:` en Filas de Transacción
* **Formato horizontal de badge (`TransactionRowView.swift`):** Añadidos `lineLimit(1)` y `fixedSize(horizontal: true, vertical: true)` a la insignia de código de operación (`Op: ...`) para evitar que se comprima verticalmente en filas con moneda extranjera y cliente.

### [v2.4.0] — Filtro Inteligente Anti-Falsos-Positivos, Perfil Empresa con Roles y Fix Bulk Sync Supabase
* **Fix de sincronización masiva en Supabase (`SupabaseService.swift`, `FinanceStore.swift`):** Corregido el payload de `upsertTransactions` enviando `NSNull()` explícito para `operation_code` y `receipt_fingerprint` cuando son nulos (PostgREST exige claves idénticas en inserciones múltiples), y asegurado el seeding/subida automática para `demo@finflow.ai`.
* **Cuentas nuevas limpias + Perfil Empresa con Roles (`AccountProfile.swift`, `OnboardingView.swift`, `DashboardView.swift`, `SettingsView.swift`):** Eliminado el interruptor de ejemplos en el Onboarding (toda cuenta nueva empieza en 0; solo `demo@finflow.ai` carga ejemplos). Habilitada la selección de **Empresa** con nombre y rol (`Jefe / Administrador`, `Subjefe / Supervisor`, `Trabajador`).
* **Filtro Anti-Falsos-Positivos en Auto-Captura (`ReceiptScannerService.swift`, `ScreenshotAutoDetectorService.swift`, `ContentView.swift`):** Ignora automáticamente capturas tomadas dentro de la propia app (`UIApplication.userDidTakeScreenshotNotification` + marcadores de UI propios) y descarta fotos/capturas cotidianas sin señales financieras claras (`isLikelyFinancialDocument`).
* **Formato de filas (`TransactionRowView.swift`):** Corregido el ajuste de línea de fecha/hora exacta para evitar saltos de línea excesivos.

### [v2.3.0] — Sincronización Multi-Dispositivo en Tiempo Real con Supabase
* **Cliente REST autenticado en la nube (`SupabaseService.swift`):** Añadidos `fetchProfile`, `upsertProfile`, `fetchTransactions`, `upsertTransactions` y `deleteTransactions` sobre PostgreSQL (`/rest/v1/`) con envío de JWT, refresco automático de sesión ante `401` y aviso claro si `Confirm email` está activo al registrarse.
* **Sincronización automática + Caché Offline (`FinanceStore.swift`, `ContentView.swift`):** Al iniciar sesión o volver a la app (`refreshFromCloud`), descarga perfil y transacciones desde Supabase; al crear/eliminar movimientos o editar el perfil, guarda en caché local y sincroniza con la nube en segundo plano. Si es la primera entrada de `demo@finflow.ai` sin datos en Supabase, sube los datos de demostración iniciales a la nube.

### [v2.2.0] — Autenticación Segura (Supabase + Keychain + 2FA), Cuenta Demo y Cámara con Galería
* **Autenticación y Seguridad (`KeychainService.swift`, `SupabaseConfig.swift`, `SupabaseService.swift`, `AuthView.swift`, `supabase_schema.sql`):** Añadido inicio de sesión/registro con soporte para **Supabase Auth** (contraseñas hasheadas en servidor, **JWT de corta duración**, Refresh Token y **2FA TOTP**), almacenamiento de tokens en **iOS Keychain**, esquema PostgreSQL con **Row Level Security (RLS)** y conectado el proyecto Supabase en `SupabaseConfig.swift`.
* **Cuentas Nuevas desde Cero + Cuenta Demo (`PersistenceService.swift`, `FinanceStore.swift`, `ContentView.swift`, `SettingsView.swift`):** Persistencia aislada por `userId` (`finflow_database_<userId>.json`). Toda cuenta nueva empieza en blanco (0 movimientos); al iniciar sesión con la cuenta demo (`demo@finflow.ai` / `DemoFinFlow2026!`) se cargan los datos de demostración.
* **Cámara con Miniatura de Galería (`CameraWithGalleryView.swift`, `AddTransactionView.swift`):** Se mantienen 2 botones limpios; el botón de cámara abre la cámara con una miniatura de la última foto en la esquina inferior izquierda que abre la galería completa (`PhotosPicker`).

### [v2.1.2] — Detección de Fechas Parciales/Relativas y Anti-Duplicados Multi-Criterio
* **Precisión de fecha en transacciones (`Transaction.swift`, `TransactionRowView.swift`, `AppGroupBridge.swift`, `ShareViewController.swift`):** Añadido `DatePrecision` (`.exactDateTime`, `.dateOnly`, `.approximate`) para distinguir cuando el comprobante trae fecha y hora exacta, solo día/mes sin hora (ej. BCP `"29 Noviembre"`), o no trae fecha.
* **Lectura de fechas relativas y parciales en OCR (`ReceiptScannerService.swift`):** Añadido soporte para `"Hoy HH:mm"`, `"Ayer HH:mm"` (Yape), `"28 nov. 2026 - 10:00 pm"`, y `"29 Noviembre"` sin año (BCP), ignorando la hora de la barra de estado del iPhone en la primera línea de capturas. Siempre pre-llena la fecha real leída del comprobante/PDF en lugar de la fecha del registro.
* **Motor Anti-Duplicados Multi-Criterio (`FinanceStore.swift`, `QuickConfirmTransactionSheet.swift`, `AddTransactionView.swift`, `QuickExpressRegisterView.swift`):** [`findDuplicateMatch`](file:///Users/mathi/.gemini/antigravity/scratch/FinFlowAI/FinFlowAI/ViewModels/FinanceStore.swift) ahora verifica por ID de captura, Nro. de operación, huella del comprobante, coincidencia exacta (±2 min), mismo día con fecha sin hora (ej. Yape vs BCP), similitud normalizada de nombre/comercio (`"Yape Roxana Mam"` vs `"Roxana Mam*"`, `"Lapala artesanal p"` vs `"Lapala Artesanal Panaderia"`), categoría y monto cuando no hay fecha en la imagen.
* **Proyecto Xcode (`generate_xcodeproj.py`):** Incluido `Models/Transaction.swift` en `FinFlowShareExtension`.

### [v2.1.1] — Motor OCR Anti-Errores para Boletas Físicas Reales
* **Agrupación espacial de columnas y orientación EXIF (`ReceiptScannerService.swift`):** Se pasa la `CGImagePropertyOrientation` correcta a `VNImageRequestHandler` y se agrupan las cajas de texto por fila visual (`boundingBox.midY`) ordenadas de izquierda a derecha, reconstruyendo líneas en dos columnas (ej. `IMPORTE TOTAL S/ 16.80`).
* **Enmascaramiento de fechas/horas/códigos y límites estrictos (`ReceiptScannerService.swift`):** Se normalizan espacios OCR alrededor de decimales (ej. `16 .80` → `16.80`), se soportan fechas separadas por puntos (`25.11.26`), y se excluyen fechas, horas, fracciones (`80/100`), porcentajes, RUC, códigos de barras y tarjetas antes de extraer precios, evitando confundir fechas como `25.11.26` con montos (`25.11`).
* **Sistema de puntuación y validación cruzada de totales (`ReceiptScannerService.swift`):** Reemplazo de la heurística simple de "valor máximo" por un motor de puntaje que pondera `TOTAL A PAGAR` / `IMPORTE TOTAL`, pagos (`TARJ BANC`, `EFECTIVO`), `SUBTOTAL`, monto en letras en español (`DIECISEIS Y 80/100 SOLES`), repetición entre secciones y penalización de `VUELTO`, `I.G.V.`, `OP. GRAVADA/EXONERADA` o fragmentos menores al subtotal. También extrae serie-correlativo SUNAT (ej. `BBH4-00172558`) como `operationCode`.

### [v2.1.0] — Perfiles Individuales, Registro Sin Fricción (0-Fricción) y Anti-Duplicados por Fecha Exacta
* **Onboarding y Enfoque Individual (`AccountProfile.swift`, `OnboardingView.swift`, `FinanceStore.swift`):** Añadido selector de tipo de cuenta (**Persona Individual** vs **Empresa** en estado Próximamente) y dos enfoques individuales: **Freelancer / Proyectos impredecibles** (con cálculo de reserva y cobros pendientes) y **Trabajador Independiente / Sueldo Fijo** (con sueldo mensual en moneda local o extranjera, cálculo de cuánto queda libre al mes y ritmo diario).
* **Dashboard, Analytics y Categorías Personalizadas (`DashboardView.swift`, `AnalyticsView.swift`, `Category.swift`, `SettingsView.swift`):** Añadidas categorías personales (`Proyectos Freelance`, `Sueldo / Salario`, `Ventas Diarias`, `Alimentación & Delivery`, `Transporte & Movilidad`, `Vivienda & Servicios`, etc.) y tarjetas de resumen adaptadas al perfil activo.
* **Fecha/Hora Exacta y Prevención de Duplicados (`Transaction.swift`, `TransactionRowView.swift`, `TransactionListView.swift`, `AddTransactionView.swift`, `FinanceStore.swift`):** Todos los movimientos ahora guardan y muestran fecha y hora exacta (`[.date, .hourAndMinute]`), código de operación (`operationCode`), `sourceAssetID` y `receiptFingerprint`. Implementada detección automática de posibles duplicados (±2 min, mismo monto/moneda/tipo o mismo código/captura) con alerta antes de guardar, además de corregir el borrado en listas filtradas.
* **Auto-Detección de Capturas Recientes en Ventana Configurable (`ScreenshotAutoDetectorService.swift`, `QuickConfirmTransactionSheet.swift`, `ContentView.swift`, `SettingsView.swift`):** Modo activable/desactivable que, al abrir o volver a la app dentro de una ventana configurable (2 min por defecto) tras tomar una captura (Yape, BCP, Interbank, boleta), analiza automáticamente la imagen no procesada con Apple Vision OCR y abre una confirmación en 1 toque con contador y descarte persistente (`processedAssetIDs` en `PersistenceService.swift`).
* **Soporte de PDFs y OCR Bancario Mejorado (`ReceiptScannerService.swift`, `AddTransactionView.swift`, `DashboardView.swift`):** Añadido soporte `PDFKit` + Vision OCR para importar archivos PDF e imágenes, con detección automática de Ingreso vs Gasto, fecha/hora exacta y número de operación.
* **Registro Express de Alta Frecuencia (`QuickExpressRegisterView.swift`):** Nueva vista de registro en 1 toque con atajos personalizables (`QuickPreset`), chips de monto y **Modo Ráfaga** para registrar múltiples movimientos pequeños seguidos.
* **Centro de Control (iOS 18+), Widgets, App Intents y Share Extension (`ControlsExtension/`, `ShareExtension/`, `SharedIntents/`, `Intents/`, `AppGroupBridge.swift`, `generate_xcodeproj.py`):** Añadidos `ControlWidget` para el Centro de Control, Widget de acceso rápido, `AppShortcutsProvider`, `ShareExtension` para recibir capturas/PDFs directamente desde bancos o Archivos vía App Group (`group.com.finflow.FinFlowAI`), y deep links `finflowai://`.

### [v2.0.0] — Implementación Completa de la Suite Financiera
* **Persistencia permanente:** Creado `PersistenceService.swift` para guardar transacciones, presupuestos y cuentas en disco.
* **Escáner con Cámara (Apple Vision OCR):** Creados `ReceiptScannerService.swift` e `ImagePickerView.swift` con permisos en `Info.plist`.
* **Cotizaciones SUNAT vs. Mercado:** Creado soporte para Compra/Venta y consulta en vivo en `CurrencyConverterService.swift`.
* **Gráficos Swift Charts:** Añadida distribución de gastos por categoría en `DashboardView.swift`.
* **Exportador PDF:** Creado `PDFReportGenerator.swift` con botón de compartir en el Dashboard.
* **Módulo de Presupuestos y Cuentas:** Creada la vista `BudgetsAndPendingView.swift` y modelos `Budget.swift` y `PendingInvoice.swift`.
* **Proyecciones de Caja:** Implementada proyección a 30, 60 y 90 días en `FinanceStore.swift` y `AnalyticsView.swift`.

### [v1.0.0] — MVP Base Inicial
* Creación de la estructura del proyecto en SwiftUI con soporte multimoneda y dashboard base.
* Corrección de formato en una sola línea para `CurrencyBadge.swift`.
