import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let pastaDeBackup = PastaDeBackup()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    pastaDeBackup.ligar(engineBridge.applicationRegistrar.messenger())
  }
}

/// Pasta escolhida pelo usuário no app Arquivos (ex.: iCloud Drive), onde o
/// backup do dia é gravado. O iPhone lembra da permissão por um "bookmark".
/// Não precisa de conta paga da Apple. O lado Dart fica em pasta_iphone.dart.
final class PastaDeBackup: NSObject, UIDocumentPickerDelegate {
  private let chave = "pastaDeBackup"
  private let fila = DispatchQueue(label: "capotraste.backup")
  private var esperando: FlutterResult?

  func ligar(_ messenger: FlutterBinaryMessenger) {
    let canal = FlutterMethodChannel(name: "capotraste/pasta", binaryMessenger: messenger)
    canal.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(nil) }
      switch call.method {
      case "nome":
        self.fila.async {
          let nome = self.pasta().map(self.nomeDe)
          DispatchQueue.main.async { result(nome) }
        }
      case "escolher":
        self.escolher(result)
      case "gravar":
        guard let a = call.arguments as? [String: Any],
          let nome = a["nome"] as? String,
          let dados = a["dados"] as? String,
          let prefixo = a["prefixo"] as? String,
          let manter = a["manter"] as? Int
        else { return result(FlutterError(code: "args", message: "argumentos", details: nil)) }
        self.fila.async {
          do {
            let onde = try self.gravar(nome, dados, prefixo, manter)
            DispatchQueue.main.async { result(onde) }
          } catch {
            let texto = error.localizedDescription
            DispatchQueue.main.async {
              result(FlutterError(code: "gravar", message: texto, details: nil))
            }
          }
        }
      #if DEBUG
        case "pastaDeTeste":  // só para o teste automático no simulador
          do {
            let url = URL(fileURLWithPath: call.arguments as? String ?? "")
            try self.lembrar(url)
            result(self.nomeDe(url))
          } catch {
            result(FlutterError(code: "teste", message: error.localizedDescription, details: nil))
          }
      #endif
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func nomeDe(_ url: URL) -> String {
    url.lastPathComponent == "com~apple~CloudDocs" ? "iCloud Drive" : url.lastPathComponent
  }

  private func lembrar(_ url: URL) throws {
    UserDefaults.standard.set(try url.bookmarkData(), forKey: chave)
  }

  private func pasta() -> URL? {
    guard let dados = UserDefaults.standard.data(forKey: chave) else { return nil }
    var velho = false
    guard let url = try? URL(resolvingBookmarkData: dados, bookmarkDataIsStale: &velho)
    else { return nil }
    if velho {
      let acesso = url.startAccessingSecurityScopedResource()
      try? lembrar(url)
      if acesso { url.stopAccessingSecurityScopedResource() }
    }
    return url
  }

  // ───────────── escolher a pasta ─────────────

  private func escolher(_ result: @escaping FlutterResult) {
    guard esperando == nil else {
      return result(FlutterError(code: "aberto", message: "A escolha já está aberta", details: nil))
    }
    let janelas = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
    guard var tela = (janelas.first { $0.isKeyWindow } ?? janelas.first)?.rootViewController
    else { return result(FlutterError(code: "tela", message: "Sem tela", details: nil)) }
    while let outra = tela.presentedViewController { tela = outra }
    esperando = result
    let p = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
    p.delegate = self
    p.allowsMultipleSelection = false
    tela.present(p, animated: true)
  }

  private func responder(_ valor: Any?) {
    let r = esperando
    esperando = nil
    r?(valor)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    responder(nil)
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    guard let url = urls.first else { return responder(nil) }
    let acesso = url.startAccessingSecurityScopedResource()
    defer { if acesso { url.stopAccessingSecurityScopedResource() } }
    do {
      try lembrar(url)
      responder(nomeDe(url))
    } catch {
      responder(FlutterError(code: "pasta", message: error.localizedDescription, details: nil))
    }
  }

  // ───────────── gravar ─────────────

  private func gravar(_ nome: String, _ dados: String, _ prefixo: String, _ manter: Int) throws
    -> String?
  {
    guard let dir = pasta() else { return nil }
    let acesso = dir.startAccessingSecurityScopedResource()
    defer { if acesso { dir.stopAccessingSecurityScopedResource() } }

    var erroDaCoordenacao: NSError?
    var erroAoGravar: Error?
    NSFileCoordinator().coordinate(
      writingItemAt: dir.appendingPathComponent(nome), options: .forReplacing,
      error: &erroDaCoordenacao
    ) { url in
      do { try Data(dados.utf8).write(to: url, options: .atomic) } catch { erroAoGravar = error }
    }
    if let e = erroDaCoordenacao ?? erroAoGravar { throw e }

    // guarda só os últimos; mexe apenas nos arquivos com o nosso prefixo
    let nossos = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
      .filter { $0.hasPrefix(prefixo) && $0.hasSuffix(".json") }
      .sorted(by: >)
    for velho in nossos.dropFirst(manter) {
      NSFileCoordinator().coordinate(
        writingItemAt: dir.appendingPathComponent(velho), options: .forDeleting, error: nil
      ) { try? FileManager.default.removeItem(at: $0) }
    }
    return nomeDe(dir)
  }
}
