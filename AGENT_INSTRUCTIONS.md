# INSTRUCCIONES PARA AGENTES DE IA (FINFLOW AI)

Cualquier agente de IA que trabaje en este proyecto debe cumplir con las siguientes directivas:

1. **Contexto del Proyecto:** Lee [`README.md`](README.md) ubicado en la raíz del proyecto para comprender toda la arquitectura, modelos, lógica multimoneda y servicios.
2. **Registro Obligatorio de Cambios:** Siempre que agregues, edites o refactorices código, debes actualizar la sección `10. Historial de Cambios (Changelog)` en el archivo [`README.md`](README.md), indicando qué hiciste y qué archivos modificaste.
3. **Nuevos Archivos Swift:** Si creas nuevos archivos `.swift`, ejecuta inmediatamente el script generador de Xcode:
   ```bash
   python3 /Users/mathi/.gemini/antigravity/scratch/generate_xcodeproj.py
   ```
4. **Verificación de Compilación:** Antes de entregar tu respuesta al usuario, compila el proyecto para asegurar que no haya errores de sintaxis:
   ```bash
   xcodebuild -project /Users/mathi/.gemini/antigravity/scratch/FinFlowAI/FinFlowAI.xcodeproj -scheme FinFlowAI -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath /Users/mathi/.gemini/antigravity/scratch/DerivedData build
   ```
