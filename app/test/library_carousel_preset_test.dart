// Título do carrossel abre a Minha Lista devidamente
// pré-configurada (Leandro, 29/12/2026): Continuar abre o
// mesmo conjunto e a mesma ordem de atividade da fileira;
// Minha Lista abre Todos por atualizado recente.
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/main.dart';
import 'package:poteplay/simkl.dart';

void main() {
  MediaItem item(String title, String status, {DateTime? libraryAt}) =>
      MediaItem(
        title: title,
        endpointType: 'tv',
        status: status,
        libraryAt: libraryAt,
      );

  test('preset Continuar preserva conjunto e ordem da fileira', () {
    // Ordem já é a de atividade da fonte; o segundo entrou
    // por progresso retomável estando em Quero assistir e
    // não pode cair no filtro de status Assistindo.
    final row = [
      item('Episódio novo', 'watching', libraryAt: DateTime(2026, 1, 1)),
      item('Começado', 'plantowatch', libraryAt: DateTime(2026, 12, 1)),
      item('Assistindo antigo', 'watching'),
    ];
    final out = applyTitleListFilters(
      row,
      const TitleListFilters(
        showStatus: true,
        status: 'watching',
        sort: TitleSortFilter.activity,
      ),
    );
    expect(out.map((i) => i.title), [
      'Episódio novo',
      'Começado',
      'Assistindo antigo',
    ]);
  });

  test('preset Minha Lista: Todos por atualizado recente', () {
    final out = applyTitleListFilters(
      [
        item('Antigo', 'completed', libraryAt: DateTime(2026, 1, 1)),
        item('Recente', 'watching', libraryAt: DateTime(2026, 12, 1)),
      ],
      const TitleListFilters(showStatus: true, sort: TitleSortFilter.updated),
    );
    expect(out.map((i) => i.title), ['Recente', 'Antigo']);
  });
}
