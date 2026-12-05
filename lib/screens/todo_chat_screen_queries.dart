part of 'todo_chat_screen.dart';

mixin _TodoChatQueries on _TodoChatScreenStateBase {
  @override
  AiQueryToolService _createQueryToolService() {
    final dataSource = AiQueryDataSource(
      resolveUsername: () async => widget.username,
      coursesProvider: () => _courses,
      teamsProvider: () => _teams,
      conflictsProvider: () => widget.conflicts,
      requestLocationPermission: () async {
        final result = await PermissionRequestCoordinator(context: context)
            .request(AppPermissionKind.location);
        return result.status;
      },
    );
    return dataSource.createQueryToolService(allowLocationPrompt: mounted);
  }
}
