abstract final class OnboardingKeys {
  static const overlay = 'tutorial.overlay';
  static const card = 'tutorial.card';
  static const title = 'tutorial.title';
  static const counter = 'tutorial.counter';
  static const next = 'tutorial.next';
  static const previous = 'tutorial.previous';
  static const skip = 'tutorial.skip';
  static const practiceDone = 'tutorial.practice_done';

  static const welcome = 'tutorial.welcome';
  static const welcomeStart = 'tutorial.welcome.start';
  static const welcomeLater = 'tutorial.welcome.later';

  static const screen = 'tutorial.screen';
  static const replayAll = 'tutorial.replay_all';
  static const reset = 'tutorial.reset';
  static const resetConfirm = 'tutorial.reset.confirm';
  static const resetCancel = 'tutorial.reset.cancel';
  static String chapter(String id) => 'tutorial.chapter.$id';
  static String chapterState(String id) => 'tutorial.chapter.$id.state';
  static String chapterPlay(String id) => 'tutorial.chapter.$id.play';

  static const settingsEntry = 'settings.tutorial';
  static const help = 'shell.help';
  static const navMine = 'shell.nav.mine';
  static const navAdmin = 'shell.nav.admin';

  static const practiceBanner = 'capture.practice_banner';

  static const firstSteps = 'first_steps.card';
  static const firstStepsDismiss = 'first_steps.dismiss';
  static const firstStepsSheet = 'first_steps.sheet';
  static String firstStepsTask(String id) => 'first_steps.task.$id';
  static String firstStepsGo(String id) => 'first_steps.task.$id.go';
}
