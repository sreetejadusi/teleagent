import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/contact_entity.dart';
import '../../../domain/repositories/contacts_repository.dart';
import '../../../domain/usecases/import_contacts_usecase.dart';

enum DncFilter { all, callableOnly, dncOnly }

sealed class ContactsEvent extends Equatable {
  const ContactsEvent();
  @override
  List<Object?> get props => [];
}

class LoadContacts extends ContactsEvent {
  const LoadContacts();
}

class SearchContactsChanged extends ContactsEvent {
  final String query;
  const SearchContactsChanged(this.query);
  @override
  List<Object?> get props => [query];
}

class TagFilterChanged extends ContactsEvent {
  final String? tag;
  const TagFilterChanged(this.tag);
  @override
  List<Object?> get props => [tag];
}

class DncFilterChanged extends ContactsEvent {
  final DncFilter filter;
  const DncFilterChanged(this.filter);
  @override
  List<Object?> get props => [filter];
}

class AddSingleContact extends ContactsEvent {
  final String name;
  final String phoneNumber;
  final List<String> tags;
  final String notes;
  const AddSingleContact({
    required this.name,
    required this.phoneNumber,
    this.tags = const [],
    this.notes = '',
  });
  @override
  List<Object?> get props => [name, phoneNumber, tags, notes];
}

class ImportContactsCsv extends ContactsEvent {
  final String rawCsv;
  const ImportContactsCsv(this.rawCsv);
  @override
  List<Object?> get props => [rawCsv];
}

class ImportContactsBulkPaste extends ContactsEvent {
  final String rawText;
  const ImportContactsBulkPaste(this.rawText);
  @override
  List<Object?> get props => [rawText];
}

class ToggleContactDnc extends ContactsEvent {
  final String contactId;
  final bool isDnc;
  const ToggleContactDnc(this.contactId, this.isDnc);
  @override
  List<Object?> get props => [contactId, isDnc];
}

class ToggleContactSelection extends ContactsEvent {
  final String contactId;
  const ToggleContactSelection(this.contactId);
  @override
  List<Object?> get props => [contactId];
}

class SelectAllFilteredContacts extends ContactsEvent {
  const SelectAllFilteredContacts();
}

class ClearContactSelection extends ContactsEvent {
  const ClearContactSelection();
}

class BulkTagContacts extends ContactsEvent {
  final String tag;
  const BulkTagContacts(this.tag);
  @override
  List<Object?> get props => [tag];
}

class BulkDeleteContacts extends ContactsEvent {
  const BulkDeleteContacts();
}

class DeleteSingleContact extends ContactsEvent {
  final String contactId;
  const DeleteSingleContact(this.contactId);
  @override
  List<Object?> get props => [contactId];
}

class ClearContactsBannerMessage extends ContactsEvent {
  const ClearContactsBannerMessage();
}

class ContactsState extends Equatable {
  final List<ContactEntity> allContacts;
  final List<ContactEntity> filteredContacts;
  final List<String> availableTags;
  final String searchQuery;
  final String? selectedTag;
  final DncFilter dncFilter;
  final Set<String> selectedIds;
  final String? statusMessage;

  const ContactsState({
    this.allContacts = const [],
    this.filteredContacts = const [],
    this.availableTags = const [],
    this.searchQuery = '',
    this.selectedTag,
    this.dncFilter = DncFilter.all,
    this.selectedIds = const {},
    this.statusMessage,
  });

  int get totalCount => allContacts.length;
  int get dncCount => allContacts.where((c) => c.isDnc).length;
  int get callableCount => allContacts.where((c) => !c.isDnc).length;

  ContactsState copyWith({
    List<ContactEntity>? allContacts,
    List<ContactEntity>? filteredContacts,
    List<String>? availableTags,
    String? searchQuery,
    String? selectedTag,
    bool clearSelectedTag = false,
    DncFilter? dncFilter,
    Set<String>? selectedIds,
    String? statusMessage,
    bool clearStatusMessage = false,
  }) {
    return ContactsState(
      allContacts: allContacts ?? this.allContacts,
      filteredContacts: filteredContacts ?? this.filteredContacts,
      availableTags: availableTags ?? this.availableTags,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedTag:
          clearSelectedTag ? null : (selectedTag ?? this.selectedTag),
      dncFilter: dncFilter ?? this.dncFilter,
      selectedIds: selectedIds ?? this.selectedIds,
      statusMessage:
          clearStatusMessage ? null : (statusMessage ?? this.statusMessage),
    );
  }

  @override
  List<Object?> get props => [
        allContacts,
        filteredContacts,
        availableTags,
        searchQuery,
        selectedTag,
        dncFilter,
        selectedIds,
        statusMessage,
      ];
}

class ContactsBloc extends Bloc<ContactsEvent, ContactsState> {
  final ContactsRepository _repository;
  final ImportContactsUseCase _importUseCase;

  ContactsBloc({
    required this._repository,
    required this._importUseCase,
  }) : super(const ContactsState()) {
    on<LoadContacts>(_onLoad);
    on<SearchContactsChanged>(_onSearch);
    on<TagFilterChanged>(_onTagFilter);
    on<DncFilterChanged>(_onDncFilter);
    on<AddSingleContact>(_onAddSingle);
    on<ImportContactsCsv>(_onImportCsv);
    on<ImportContactsBulkPaste>(_onImportBulkPaste);
    on<ToggleContactDnc>(_onToggleDnc);
    on<ToggleContactSelection>(_onToggleSelection);
    on<SelectAllFilteredContacts>(_onSelectAllFiltered);
    on<ClearContactSelection>(_onClearSelection);
    on<BulkTagContacts>(_onBulkTag);
    on<BulkDeleteContacts>(_onBulkDelete);
    on<DeleteSingleContact>(_onDeleteSingle);
    on<ClearContactsBannerMessage>(_onClearMessage);
  }

  void _onLoad(LoadContacts event, Emitter<ContactsState> emit) {
    final all = _repository.getAll();
    emit(_recompute(state.copyWith(allContacts: all)));
  }

  void _onSearch(SearchContactsChanged event, Emitter<ContactsState> emit) {
    emit(_recompute(state.copyWith(searchQuery: event.query)));
  }

  void _onTagFilter(TagFilterChanged event, Emitter<ContactsState> emit) {
    emit(_recompute(
      state.copyWith(
        selectedTag: event.tag,
        clearSelectedTag: event.tag == null,
      ),
    ));
  }

  void _onDncFilter(DncFilterChanged event, Emitter<ContactsState> emit) {
    emit(_recompute(state.copyWith(dncFilter: event.filter)));
  }

  Future<void> _onAddSingle(
    AddSingleContact event,
    Emitter<ContactsState> emit,
  ) async {
    final result = await _importUseCase.single(
      name: event.name,
      phoneNumber: event.phoneNumber,
      tags: event.tags,
      notes: event.notes,
    );
    final all = _repository.getAll();
    final msg = result.added > 0
        ? 'Contact saved.'
        : (result.skippedDuplicates > 0
            ? 'Number already exists in Catalog.'
            : 'Invalid phone number.');
    emit(_recompute(state.copyWith(allContacts: all, statusMessage: msg)));
  }

  Future<void> _onImportCsv(
    ImportContactsCsv event,
    Emitter<ContactsState> emit,
  ) async {
    final res = await _importUseCase.fromCsv(event.rawCsv);
    final all = _repository.getAll();
    final msg = res.added == 0 && res.skippedDuplicates == 0
        ? 'No valid phone numbers found in CSV.'
        : 'Imported ${res.added} contacts (${res.skippedDuplicates} duplicates skipped).';
    emit(_recompute(state.copyWith(allContacts: all, statusMessage: msg)));
  }

  Future<void> _onImportBulkPaste(
    ImportContactsBulkPaste event,
    Emitter<ContactsState> emit,
  ) async {
    final res = await _importUseCase.fromBulkPaste(event.rawText);
    final all = _repository.getAll();
    final msg = res.added == 0 && res.skippedDuplicates == 0
        ? 'No valid phone numbers found in pasted text.'
        : 'Added ${res.added} contacts (${res.skippedDuplicates} duplicates skipped).';
    emit(_recompute(state.copyWith(allContacts: all, statusMessage: msg)));
  }

  Future<void> _onToggleDnc(
    ToggleContactDnc event,
    Emitter<ContactsState> emit,
  ) async {
    await _repository.toggleDnc(event.contactId, event.isDnc);
    final all = _repository.getAll();
    emit(_recompute(state.copyWith(allContacts: all)));
  }

  void _onToggleSelection(
    ToggleContactSelection event,
    Emitter<ContactsState> emit,
  ) {
    final next = Set<String>.from(state.selectedIds);
    if (!next.add(event.contactId)) {
      next.remove(event.contactId);
    }
    emit(state.copyWith(selectedIds: next));
  }

  void _onSelectAllFiltered(
    SelectAllFilteredContacts event,
    Emitter<ContactsState> emit,
  ) {
    final next = state.filteredContacts.map((e) => e.id).toSet();
    emit(state.copyWith(selectedIds: next));
  }

  void _onClearSelection(
    ClearContactSelection event,
    Emitter<ContactsState> emit,
  ) {
    emit(state.copyWith(selectedIds: const {}));
  }

  Future<void> _onBulkTag(
    BulkTagContacts event,
    Emitter<ContactsState> emit,
  ) async {
    await _repository.bulkAddTag(state.selectedIds.toList(), event.tag);
    final all = _repository.getAll();
    emit(_recompute(state.copyWith(
      allContacts: all,
      selectedIds: const {},
      statusMessage: 'Tagged ${state.selectedIds.length} contacts as "${event.tag}".',
    )));
  }

  Future<void> _onBulkDelete(
    BulkDeleteContacts event,
    Emitter<ContactsState> emit,
  ) async {
    final count = state.selectedIds.length;
    await _repository.deleteMany(state.selectedIds.toList());
    final all = _repository.getAll();
    emit(_recompute(state.copyWith(
      allContacts: all,
      selectedIds: const {},
      statusMessage: 'Deleted $count contacts.',
    )));
  }

  Future<void> _onDeleteSingle(
    DeleteSingleContact event,
    Emitter<ContactsState> emit,
  ) async {
    await _repository.deleteMany([event.contactId]);
    final nextSelected = Set<String>.from(state.selectedIds)
      ..remove(event.contactId);
    final all = _repository.getAll();
    emit(_recompute(
      state.copyWith(allContacts: all, selectedIds: nextSelected),
    ));
  }

  void _onClearMessage(
    ClearContactsBannerMessage event,
    Emitter<ContactsState> emit,
  ) {
    emit(state.copyWith(clearStatusMessage: true));
  }

  ContactsState _recompute(ContactsState draft) {
    final tagSet = <String>{};
    for (final c in draft.allContacts) {
      for (final t in c.tags) {
        if (t.trim().isNotEmpty) tagSet.add(t.trim());
      }
    }
    final tags = tagSet.toList()..sort();

    final q = draft.searchQuery.trim().toLowerCase();
    final filtered = draft.allContacts.where((c) {
      if (draft.dncFilter == DncFilter.callableOnly && c.isDnc) return false;
      if (draft.dncFilter == DncFilter.dncOnly && !c.isDnc) return false;
      if (draft.selectedTag != null && !c.tags.contains(draft.selectedTag)) {
        return false;
      }
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.phoneNumber.toLowerCase().contains(q) ||
          c.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();

    return draft.copyWith(
      availableTags: tags,
      filteredContacts: filtered,
    );
  }
}
