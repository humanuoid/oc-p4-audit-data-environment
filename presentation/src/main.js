// Point d'entrée JS du deck : importe les polices de la façon documentée
// par Fontsource — les paquets npm @fontsource installés localement sont
// importés ici, sans jamais référencer node_modules depuis le HTML.
//
// Le build est fait par esbuild (npm run slides:fonts) :
//   presentation/src/main.js  ->  presentation/dist/main.css (+ assets/)
//
// Le deck est en français : seuls les subsets latin et latin-ext (œ, É…)
// sont importés. Les graisses utilisées par le thème charte.css :
//   - Montserrat 400 et 700 (titres)
//   - Lato 400, 700 et italique 400 (corps)

import "@fontsource/montserrat/latin-400.css";
import "@fontsource/montserrat/latin-700.css";
import "@fontsource/lato/latin-400.css";
import "@fontsource/lato/latin-700.css";
import "@fontsource/lato/latin-400-italic.css";
import "@fontsource/lato/latin-ext-400.css";
import "@fontsource/lato/latin-ext-700.css";
import "@fontsource/lato/latin-ext-400-italic.css";
