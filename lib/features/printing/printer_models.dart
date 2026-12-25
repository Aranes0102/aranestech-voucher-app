enum PrinterMode {
  pt210EscPos,
  funPrintBle,
  bondPaperPdf,
}

PrinterMode parsePrinterMode(String? raw) => switch (raw) {
  'funPrintBle' => PrinterMode.funPrintBle,
  'bondPaperPdf' => PrinterMode.bondPaperPdf,
  _ => PrinterMode.pt210EscPos,
};

enum FunPrintProtocolVariant {
  gb01Mx06,
  mxw01,
}

FunPrintProtocolVariant parseFunPrintVariant(String? raw) => switch (raw) {
  'mxw01' => FunPrintProtocolVariant.mxw01,
  _ => FunPrintProtocolVariant.gb01Mx06,
};
