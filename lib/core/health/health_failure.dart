import '../api/api_exception.dart';

/// Why a change in the health area did not go through.
enum HealthFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the health area, not write it.
  readOnly,

  /// The account may not read the health area at all, or not any more.
  noAccess,

  /// The entry is for a person the account does not, or no longer, care
  /// for.
  notYours,

  /// The medication or the dose is deleted, or not for the account to
  /// write.
  gone,

  /// Blood pressure: the systolic value is not above the diastolic.
  invalidOrder,

  /// The value cannot be.
  outOfRange,

  /// The server does not take the unit for this kind of measurement.
  invalidUnit,

  /// Prevention: the kind chosen in the form was deleted meanwhile.
  typeGone,

  /// Eaten from a recipe: it does not say for how many it is.
  noServings,

  /// Eaten from a recipe: the recipe is gone.
  recipeGone,

  /// Eaten from a recipe: the account may not read the recipes any more.
  noRecipes,

  /// The server does not take what was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

HealthFailure healthFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? HealthFailure.unanswered
          : HealthFailure.offline;
    case ApiErrorKind.protocol:
      return HealthFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return HealthFailure.temporary;
    case ApiErrorKind.unauthorized:
      return HealthFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => HealthFailure.readOnly,
        'module_access_denied' => HealthFailure.noAccess,
        'cross_module_access' => HealthFailure.noRecipes,
        // "You cannot record entries for this person." names no reason.
        null => HealthFailure.notYours,
        _ => HealthFailure.refused,
      };
    case ApiErrorKind.notFound:
      return error.reason == 'recipes_recipe_not_found'
          ? HealthFailure.recipeGone
          : HealthFailure.gone;
    case ApiErrorKind.rejected:
      return switch (error.reason) {
        'health_vital_bp_order' => HealthFailure.invalidOrder,
        'health_vital_out_of_range' => HealthFailure.outOfRange,
        'health_vital_unit_invalid' => HealthFailure.invalidUnit,
        'health_prevention_selected_type_not_found' => HealthFailure.typeGone,
        'health_nutrition_recipe_no_servings' => HealthFailure.noServings,
        _ =>
          error.statusCode == 400
              ? HealthFailure.invalid
              : HealthFailure.refused,
      };
  }
}
