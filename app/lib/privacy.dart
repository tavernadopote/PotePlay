/// Privacidade e conteúdo adulto (Leandro, 22/12/2026).
///
/// Guarda central dos registros AUTOMÁTICOS do app: modo
/// privado ligado = nada entra (histórico de pesquisa,
/// progresso/continuar, marcação automática de assistido,
/// relevância da Home e base local de títulos vistos).
/// "Nunca registrar conteúdo adulto automaticamente" faz o
/// mesmo só pro conteúdo adulto, mesmo fora do modo privado.
///
/// O que a pessoa faz de propósito (marcar status/nota na
/// caixa de rastreio, por exemplo) continua valendo: é
/// escolha explícita dela, não registro automático.
///
/// Termo na tela: "conteúdo adulto" (claro pra qualquer
/// pessoa da família), não "NSFW".
class PrivacyGuard {
  PrivacyGuard._();

  /// Modo privado: só de sessão, nunca persiste. Fechar o
  /// app ou trocar de perfil desliga — ninguém fica preso
  /// nele sem perceber, e perfil infantil nem liga.
  static bool privateMode = false;

  /// Nunca registrar conteúdo adulto automaticamente.
  /// Preferência do perfil adulto, persiste.
  static bool neverRegisterAdult = true;

  /// Registro automático pode acontecer pra este título?
  static bool canAutoRegister({bool looksAdult = false}) =>
      !privateMode && !(neverRegisterAdult && looksAdult);

  /// Histórico de pesquisa: no modo privado a busca não
  /// entra no histórico (o termo pode ser qualquer coisa).
  static bool get canRecordSearch => !privateMode;
}
